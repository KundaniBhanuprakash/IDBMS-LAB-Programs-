import faiss
import numpy as np
from sentence_transformers import SentenceTransformer

schema_docs = [
    "Table Member (member_id, name, email, phone, membership_type, join_date): Stores library user profiles.",
    "Table Book (isbn, title, author, publisher, year, genre, total_copies): Master catalog of book titles.",
    "Table LibraryBranch (branch_id, name, address, city): Physical library branch locations.",
    "Table BookCopy (copy_id, isbn, branch_id, condition): Individual physical copies assigned to a branch.",
    "Table Loan (loan_id, copy_id, member_id, issue_date, due_date, return_date, fine): Tracks borrowing history and overdue fines.",
    "Relationship: Loan.copy_id references BookCopy.copy_id to identify which physical copy was borrowed.",
    "Relationship: BookCopy.isbn references Book.isbn to get title, author, and genre.",
    "Relationship: BookCopy.branch_id references LibraryBranch.branch_id to locate the branch.",
    "Relationship: Loan.member_id references Member.member_id to link loans to members.",
    "Rule: A book is currently overdue if Loan.return_date IS NULL AND Loan.due_date < CURDATE()."
]

encoder = SentenceTransformer("all-MiniLM-L6-v2")
doc_embs = encoder.encode(schema_docs, convert_to_numpy=True).astype("float32")

index = faiss.IndexFlatL2(doc_embs.shape[1])
index.add(doc_embs)

def rag_text_to_sql(question):
    q_emb = encoder.encode([question], convert_to_numpy=True).astype("float32")
    _, indices = index.search(q_emb, 3) # Retrieve top 3 schema contexts
    retrieved_context = [schema_docs[i] for i in indices[0]]
    
    prompt = f"Context:\n" + "\n".join(retrieved_context) + f"\n\nQuestion: {question}\nSQL:"
    # Simulated LLM generation grounded in retrieved context
    generated_sql = (
        "SELECT lb.name, COUNT(l.loan_id) AS overdue_count "
        "FROM Loan l JOIN BookCopy bc ON l.copy_id = bc.copy_id "
        "JOIN LibraryBranch lb ON bc.branch_id = lb.branch_id "
        "WHERE l.return_date IS NULL AND l.due_date < CURDATE() "
        "GROUP BY lb.branch_id, lb.name;"
    )
    return retrieved_context, generated_sql

ctx, sql = rag_text_to_sql("Find the number of books currently overdue per branch.")
print("Retrieved Top-3 Contexts:")
for c in ctx:
    print(" -", c)
print("\nGenerated SQL:\n", sql)
