import time
import numpy as np
import faiss
import chromadb
from sentence_transformers import SentenceTransformer

# Sample corpus scaled to 300 abstracts
base_abstracts = [
    ("P001", "Attention Is All You Need: Transformer architecture using self-attention.", 2017),
    ("P002", "BERT: Pre-training of Deep Bidirectional Transformers for Language Understanding.", 2018),
    ("P003", "Retrieval-Augmented Generation for Knowledge-Intensive NLP Tasks.", 2020),
    ("P004", "LoRA: Low-Rank Adaptation of Large Language Models for efficient fine-tuning.", 2021),
    ("P005", "LLaMA: Open and Efficient Foundation Language Models trained on public data.", 2023),
    ("P006", "Direct Preference Optimization: Your Language Model is Secretly a Reward Model.", 2023),
    ("P007", "GraphRAG: From Local to Global query-focused summarization over text corpora.", 2024),
    ("P008", "DeepSeek-R1: Incentivizing Reasoning Capability in LLMs via Reinforcement Learning.", 2025)
]
corpus = [(f"P{i:03d}", f"{base_abstracts[i % 8][1]} Variant {i}", 2017 + (i % 9)) for i in range(300)]
texts = [item[1] for item in corpus]

# (a) Embed 300 abstracts
model = SentenceTransformer("all-MiniLM-L6-v2")
t0 = time.perf_counter()
embeddings = model.encode(texts, convert_to_numpy=True).astype("float32")
embed_time = time.perf_counter() - t0
print(f"(a) Embedded {len(texts)} abstracts in {embed_time:.3f}s | Shape: {embeddings.shape}")

# (b) Build FAISS FlatL2 and IVFFlat
dim = embeddings.shape[1]
index_flat = faiss.IndexFlatL2(dim)
index_flat.add(embeddings)

quantizer = faiss.IndexFlatL2(dim)
index_ivf = faiss.IndexIVFFlat(quantizer, dim, 10) # nlist=10
index_ivf.train(embeddings)
index_ivf.add(embeddings)
index_ivf.nprobe = 3

# (c) Query latency and Recall@5
queries = [
    "transformer self-attention mechanism", "fine tuning large language models",
    "reinforcement learning reasoning", "retrieval augmented generation",
    "bidirectional pretraining", "reward model preference optimization",
    "knowledge graph summarization", "foundation models open weights",
    "neural machine translation", "vector database semantic search"
]
q_emb = model.encode(queries, convert_to_numpy=True).astype("float32")

t0 = time.perf_counter()
_, I_flat = index_flat.search(q_emb, 5)
lat_flat = (time.perf_counter() - t0) * 1000

t0 = time.perf_counter()
_, I_ivf = index_ivf.search(q_emb, 5)
lat_ivf = (time.perf_counter() - t0) * 1000

recalls = [len(set(I_flat[i]).intersection(set(I_ivf[i]))) / 5.0 for i in range(len(queries))]
print(f"(c) FlatL2 Latency: {lat_flat:.3f}ms | IVFFlat Latency: {lat_ivf:.3f}ms | Mean Recall@5: {np.mean(recalls):.2f}")

# (d) ChromaDB with Metadata Filtering
chroma_client = chromadb.PersistentClient(path="./chroma_lab_db")
if "papers" in [c.name for c in chroma_client.list_collections()]:
    chroma_client.delete_collection("papers")

collection = chroma_client.create_collection(name="papers", metadata={"hnsw:space": "cosine"})
collection.add(
    ids=[c[0] for c in corpus],
    documents=texts,
    embeddings=embeddings.tolist(),
    metadatas=[{"paper_id": c[0], "title": c[1][:30], "year": c[2]} for c in corpus]
)

res = collection.query(
    query_embeddings=[q_emb[2].tolist()],
    n_results=3,
    where={"year": {"$gte": 2022}}
)
years_returned = [m["year"] for m in res["metadatas"][0]]
print(f"(d) Chroma Filtered Query (year >= 2022) returned years: {years_returned}")

# (e) Cosine vs L2 comparison
norm_emb = embeddings / np.linalg.norm(embeddings, axis=1, keepdims=True)
norm_q = q_emb / np.linalg.norm(q_emb, axis=1, keepdims=True)
index_cos = faiss.IndexFlatIP(dim)
index_cos.add(norm_emb)
_, I_cos = index_cos.search(norm_q[:5], 5)
print(f"(e) Top-5 Match Overlap (Cosine vs L2) on Query 0: {len(set(I_flat[0]).intersection(set(I_cos[0])))}/5")
