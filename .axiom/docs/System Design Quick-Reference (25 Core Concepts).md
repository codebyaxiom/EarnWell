---
type: resource-guide
category: engineering
applies_to: [web, backend, devops]
when_to_read: "When architecting scalable backends, choosing queues, caching, idempotency keys, circuit breakers, or distributed patterns"
title: System Design Quick-Reference (25 Core Concepts)
created: 2026-12-20
updated: 2026-12-20
tags:
  - system-design
  - architecture
  - backend
  - scalability
  - distributed-systems
---

# System Design Quick-Reference (25 Core Concepts)

> Distilled from `Himanshu Raj Singour` (System Design Part 2: *"25 concepts you can't skip"*). Use this matrix during Phase 2 architecture reviews to match real bottlenecks to the simplest appropriate building block (avoid over-engineering under YAGNI).

---

| # | Concept | Use It When | Practical Pattern |
| :--- | :--- | :--- | :--- |
| 1 | **Caching** | Same data is read repeatedly | Redis, in-memory LRU, or HTTP `Cache-Control` with explicit TTL/invalidation |
| 2 | **Load Balancer** | Too much traffic for a single server | Round-robin/least-connections reverse proxy with health checks |
| 3 | **CDN** | Users are geographically far from origin | Serve static assets/JS/images from edge POPs (Cloudflare, Vercel Edge) |
| 4 | **Database Index** | Queries run slow on large tables | B-tree/GIN/composite index aligned to `WHERE`/`JOIN`/`ORDER BY` |
| 5 | **Read Replicas** | Read throughput overwhelms primary DB | Route analytical/list reads to replicas; keep writes on primary |
| 6 | **Sharding** | Dataset exceeds one DB node's capacity | Partition rows horizontally by shard key (tenant/user/region) |
| 7 | **Consistent Hashing** | Distributing keys across changing nodes | Hash ring to minimize key reshuffling when nodes join or leave |
| 8 | **Message Queue** | Slow work blocks HTTP requests | Offload emails, OCR, PDFs to workers (SQS, BullMQ, RabbitMQ, pg-boss) |
| 9 | **Pub / Sub** | One event notifies many listeners | Fan out domain events to independent subscribers without tight coupling |
| 10 | **Stream Processing** | Processing millions of live events | Ordered event logs (Kafka/Redpanda) with stateful consumers |
| 11 | **WebSockets** | Real-time bidirectional updates | Live dashboards, chat, collaborative state with reconnect backoff |
| 12 | **Rate Limiting** | Too many requests from one user/bot | Per-client token bucket or sliding window (`429 Too Many Requests`) |
| 13 | **API Gateway** | Single entry point for multiple services | Centralize auth, TLS, routing, throttling, and request validation |
| 14 | **Circuit Breaker** | One failing dependency cascades failures | Fail fast and degrade gracefully after repeated upstream errors |
| 15 | **Replication** | Data must survive a server crash | Synchronous/async copies across nodes/zones with automated backups |
| 16 | **Leader Election** | Exactly one node coordinates shared work | Lease/consensus lock (Raft, etcd, advisory lock) to avoid split-brain |
| 17 | **CAP Theorem** | Network split forces a trade-off | Choose Consistency vs Availability per workflow (e.g. payments = CP) |
| 18 | **SQL Transactions** | Money, inventory, strict consistency | ACID transactions with row locking or serializable invariants |
| 19 | **NoSQL** | Massive scale with flexible schema | Document/KV/wide-column stores tailored to known access patterns |
| 20 | **Saga Pattern** | Workflow spans multiple services/DBs | Sequenced local transactions paired with compensating rollback actions |
| 21 | **Object Storage** | Storing images, videos, and large files | S3 / Supabase Storage / R2 instead of BLOBs inside relational rows |
| 22 | **Search Index** | Full-text queries across huge text | PostgreSQL FTS, Meilisearch, Typesense, or Elasticsearch |
| 23 | **Bloom Filter** | Cheap probabilistic existence checks | Avoid DB lookups for definitely-absent keys (accept small false positives) |
| 24 | **Idempotency Key** | Preventing double payments on retries | Client sends unique key; server caches and returns first committed result |
| 25 | **Monitoring** | Knowing immediately when systems break | Health endpoints, latency/error metrics, structured logs, and alerting |

## Related Standards
- [[03 Resources/Scale, Performance & Technical SEO Launch Playbook|Scale, Performance & Technical SEO Launch Playbook]]
- [[03 Resources/The Production Engineering Triad - CI-CD, DIP, and YAGNI|The Production Engineering Triad]]
- [[03 Resources/Zero Trust Microservices Architecture - The Condo Security Model (mTLS, Gateways, OPA)|Zero Trust Microservices Architecture]]
