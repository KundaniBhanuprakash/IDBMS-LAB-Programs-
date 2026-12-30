import pymongo
import random
import time
from datetime import datetime, timedelta

client = pymongo.MongoClient("mongodb://localhost:27017/")
db = client["ml_experiments_db"]
col = db["experiments"]
col.drop()

models = ["ResNet50", "BERT-Base", "XGBoost", "ViT-B16"]
optimizers = ["Adam", "SGD", "AdamW"]
datasets = ["ImageNet", "GLUE", "CIFAR-100"]
tags_pool = [["production-ready", "v1"], ["baseline"], ["production-ready", "tuned"], ["experimental"]]

# (a) Insert 30 experiment documents
docs = []
for i in range(1, 31):
    val_acc = round(random.uniform(0.75, 0.96), 4)
    docs.append({
        "experiment_id": f"EXP_{i:03d}",
        "model_name": random.choice(models),
        "hyperparameters": {
            "lr": random.choice([0.001, 0.0005, 0.01]),
            "batch_size": random.choice([32, 64, 128]),
            "epochs": random.choice([10, 20, 50]),
            "optimizer": random.choice(optimizers)
        },
        "dataset": {
            "name": random.choice(datasets),
            "version": "1.0",
            "split_ratio": "80:10:10"
        },
        "metrics": {
            "train_acc": round(val_acc + 0.02, 4),
            "val_acc": val_acc,
            "test_acc": round(val_acc - 0.01, 4),
            "f1": round(val_acc - 0.015, 4),
            "auc": round(val_acc + 0.01, 4)
        },
        "training_time_sec": random.randint(120, 3600),
        "created_at": datetime.utcnow() - timedelta(days=random.randint(0, 14)),
        "tags": random.choice(tags_pool)
    })
col.insert_many(docs)

# (b) 5 Aggregation Pipelines
# 1. Top-3 experiments by val_acc per model_name
q1 = list(col.aggregate([
    {"$sort": {"metrics.val_acc": -1}},
    {"$group": {"_id": "$model_name", "top_exps": {"$push": {"id": "$experiment_id", "val_acc": "$metrics.val_acc"}}}},
    {"$project": {"top_3": {"$slice": ["$top_exps", 3]}}}
]))

# 2. Average training_time_sec grouped by dataset.name
q2 = list(col.aggregate([
    {"$group": {"_id": "$dataset.name", "avg_time": {"$avg": "$training_time_sec"}}}
]))

# 3. test_acc > 0.90 and tags contains 'production-ready'
q3 = list(col.find({"metrics.test_acc": {"$gt": 0.90}, "tags": "production-ready"}, {"_id": 0, "experiment_id": 1, "metrics.test_acc": 1}))

# 4. Standard deviation of val_acc per optimizer type
q4 = list(col.aggregate([
    {"$group": {"_id": "$hyperparameters.optimizer", "std_dev_val_acc": {"$stdDevPop": "$metrics.val_acc"}}}
]))

# 5. Experiments in last 7 days sorted by AUC descending
seven_days_ago = datetime.utcnow() - timedelta(days=7)
q5 = list(col.find({"created_at": {"$gte": seven_days_ago}}, {"_id": 0, "experiment_id": 1, "metrics.auc": 1}).sort("metrics.auc", -1))

print("Q1 (Top 3 per Model):", q1[0])
print("Q2 (Avg Time per Dataset):", q2)
print("Q3 (Prod Ready > 0.90):", len(q3), "docs found")
print("Q4 (StdDev per Optimizer):", q4)
print("Q5 (Last 7 Days Top AUC):", q5[:2])

# (c) & (d) Compound Index & Benchmark (30 vs 3,000 docs)
def measure_query():
    t0 = time.perf_counter()
    list(col.find({"model_name": "ResNet50"}).sort("metrics.val_acc", -1))
    return (time.perf_counter() - t0) * 1000

t_30_no_idx = measure_query()
col.create_index([("model_name", 1), ("metrics.val_acc", -1)])
exp_stats = col.find({"model_name": "ResNet50"}).sort("metrics.val_acc", -1).explain()["executionStats"]
t_30_idx = measure_query()

# Scale to 3,000 docs
col.drop_indexes()
extra_docs = [{**d, "_id": None, "experiment_id": f"BULK_{i}"} for i in range(2970) for d in [docs[0]]]
for d in extra_docs: del d["_id"]
col.insert_many(extra_docs)

t_3000_no_idx = measure_query()
col.create_index([("model_name", 1), ("metrics.val_acc", -1)])
t_3000_idx = measure_query()

print(f"\nIndex Used in Explain: {exp_stats['executionStages']['inputStage']['stage']}")
print(f"Benchmark (30 docs)   -> No Index: {t_30_no_idx:.3f} ms | With Index: {t_30_idx:.3f} ms")
print(f"Benchmark (3000 docs) -> No Index: {t_3000_no_idx:.3f} ms | With Index: {t_3000_idx:.3f} ms")
