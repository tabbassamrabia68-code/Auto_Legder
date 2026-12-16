# AutoLedger
### Smart Vehicle Inventory, History & Verification Management System

AutoLedger is a vehicle dealership management platform designed to bring vehicle records and day-to-day dealership workflows into one place. It connects inventory, purchasing, sales, payments, ownership history, documents, inspections, maintenance, verification, and reporting through a centralized application.

> **Manage Vehicles. Track History. Verify with Confidence.**

## Project Overview

Dealership information is often spread across separate files and manual records. AutoLedger aims to make this information easier to organize, trace, and review by maintaining related business records in a structured database and presenting operational information through a web dashboard.

## Core Modules

- **Overview Dashboard** — at-a-glance business and inventory information.
- **Vehicles & Inventory** — vehicle profiles, availability, condition, and stock status.
- **Suppliers & Customers** — business contacts and related records.
- **Purchases** — purchase records, suppliers, items, and received vehicles.
- **Sales** — sales records and vehicle transaction details.
- **Payments** — payment and refund records, methods, and statuses.
- **Owners & Ownership History** — current and historical vehicle ownership links.
- **Documents** — vehicle documents and expiry tracking.
- **Inspections & Verification** — inspection results and verification records.
- **Maintenance** — service history, repairs, and associated costs.
- **Reports** — operational and financial summaries.
- **Audit & Access Management** — activity records and role/permission-based access where configured.

## Technology

| Technology | Role |
|---|---|
| Python | Backend application |
| FastAPI | REST API |
| PostgreSQL | Relational database |
| SQL | Data modelling and queries |
| HTML, CSS, JavaScript | Web interface |
| Git & GitHub | Source control |
| Vercel | Deployment platform used for the web project |

## Architecture & Data

AutoLedger uses a relational PostgreSQL database to keep connected dealership records organized. Core data areas include:

- Businesses, users, memberships, and roles
- Vehicles and vehicle inventory
- Suppliers and customers
- Purchases, sales, and payments
- Owners and ownership records
- Documents, inspections, and verification records
- Service, repair, and mileage records
- Audit logs

The application is designed around business-scoped access so that business records can be separated by the active business context. Actual permissions depend on the account's assigned role and the application's configuration.

## Run Locally

### Prerequisites

- Python 3.12 or newer
- PostgreSQL (the project has been developed with PostgreSQL 18)
- Git

### 1. Clone the repository

```bash
git clone https://github.com/tabbassamrabia68-code/Auto_Legder.git
cd Auto_Legder
```

### 2. Create and activate a virtual environment

Windows PowerShell:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
```

### 3. Install dependencies

```powershell
pip install -r requirements.txt
```

### 4. Configure environment variables

Create a local `.env` file based on the configuration expected by the project. Set the PostgreSQL connection details and required application secrets.

**Security:** Never commit `.env` files, database passwords, API keys, authentication secrets, or other credentials to GitHub.

### 5. Start the API

```powershell
uvicorn backend.main:app --host 127.0.0.1 --port 8002 --reload
```

### 6. Check API health

Open the following endpoint after starting the backend:

```text
http://127.0.0.1:8002/api/health
```

The health endpoint should report whether the API and database connection are available.

> Database setup and migrations must follow the migration files and instructions in the repository. Back up existing data before applying database changes. Do not reset a database containing project data.

## Configuration Notes

- Keep secrets in environment variables, not source files.
- Use a dedicated test database when running automated tests.
- Review database migrations before applying them to an existing database.
- Confirm the configured database and environment before running any data-changing command.

## Project Links

- **GitHub repository:** https://github.com/tabbassamrabia68-code/Auto_Legder
- **Live project website:** https://auto-legder-git-main-rabia-tabbassam.vercel.app

## Developer

**Rabia Tabbassam**  
BS Mathematics Student | Python Developer | Data Analytics Enthusiast | AI Automation Engineer

**Project type:** Database Management System (DBMS)  
**Academic roll number:** BSM-24-27

## Project Vision

The goal of AutoLedger is to support more organized, transparent, and data-informed vehicle dealership operations. By connecting inventory and transaction records with ownership history, inspections, documents, and maintenance information, the platform provides a foundation for managing a vehicle's business lifecycle in one system.

---

*AutoLedger — Manage Vehicles. Track History. Verify with Confidence.*
