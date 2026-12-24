# CloudTrack Application Source

## Architecture Mapping

| Directory | AWS Tier | Runtime |
| :--- | :--- | :--- |
| `backend/` | Private Application Tier (EC2 ASG behind ALB) | Dockerized Python 3.12 + FastAPI + Uvicorn + `psycopg` + `boto3` |
| `frontend/` | Presentation Tier (Private S3 + CloudFront OAC) | Zero-dependency HTML5 / CSS3 / Vanilla JS dashboard |
| `docker-compose.yml` | Local Developer Sandbox | PostgreSQL 16 + FastAPI + Nginx multi-origin proxy (`http://localhost:8080`) |

## Key Production Features
- **Zero Hardcoded Secrets:** In AWS, `DB_SECRET_ARN` directs `app/config.py` to fetch RDS PostgreSQL credentials securely from **AWS Secrets Manager** via the EC2 IAM Instance Profile (`boto3`), with in-memory TTL caching.
- **TLS Database Connectivity:** Enforces `sslmode=require` whenever `DB_SECRET_ARN` is active (matching `rds.force_ssl = 1`).
- **Health & Readiness Endpoints:** `GET /api/health` (ALB liveness) and `GET /api/health/db` (live RDS PostgreSQL + TLS verification).
- **Non-Root Container Hardening:** `Dockerfile` runs as unprivileged system user `cloudtrack`.
- **Automated Unit Tests:** `backend/tests/test_api.py` runs fast API contract and failure-mode (`503`, `404`, `422`) tests via `pytest`.

## Local Execution Commands

```powershell
# Run automated backend unit tests
cd application\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
pytest -v

# Run full 3-tier stack locally via Docker Compose
cd ..
Copy-Item .env.example .env
# Edit .env to set a local DB_PASSWORD
docker compose up --build
# Open http://localhost:8080
```
