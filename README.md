# Text-to-SQL for Medical Eye-Care Dataset

A natural language to SQL pipeline that lets users query a medical eye-care dataset using plain English. Built with **Llama 3.1 8B** (via Ollama), using only HTTP/curl—no Python SDK or agent frameworks.

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Setup](#setup)
- [How to Run](#how-to-run)
- [Step-by-Step Process](#step-by-step-process)
- [File Structure](#file-structure)
- [Example Queries](#example-queries)
- [Troubleshooting](#troubleshooting)

---

## Overview

Users ask questions in natural language (e.g., *"How many patients had glaucoma?"*). The system:

1. **Identifies intent** — Maps the question to columns, filters, and aggregation (count/list)
2. **Resolves values** — Converts user-friendly terms (e.g., "right eye") to storage format (e.g., `1`)
3. **Generates SQL** — Produces a valid `SELECT` query
4. **Executes** — Runs the query on the dataset and returns results

The model **never sees the actual data**. It uses only the schema (Description.csv) to understand intent. Data access happens only in the final SQL execution step.

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│  User Question (natural language)                                            │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  STEP 1: Intent Classification                                               │
│  Input:  schema_and_instructions.txt + user question                         │
│  Output: intent.json (columns, filters, aggregation)                         │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  STEP 2a: Value Resolution                                                   │
│  Input:  value_resolver_instructions.txt + intent.json                       │
│  Output: resolved_intent.json (filter values in storage format)              │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  STEP 2b: SQL Generation                                                     │
│  Input:  sql_generator_instructions.txt + resolved_intent.json              │
│  Output: SELECT query                                                        │
└─────────────────────────────────────────────────────────────────────────────┘
                                      │
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  STEP 3: Execute                                                             │
│  Input:  generated SQL                                                       │
│  Output: Query results (printed to terminal)                                 │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## Prerequisites

| Requirement | Purpose |
|-------------|---------|
| **Ollama** | Runs Llama 3.1 8B locally |
| **Llama 3.1 8B** | `llama3.1:8b` model in Ollama |
| **jq** | Builds and parses JSON for curl |
| **curl** | Sends HTTP requests to Ollama |
| **sqlite3** | Runs generated SQL on the dataset |
| **Python 3** | Extracts JSON from model output (Step 2a) |

### Install Ollama

- Download from [ollama.ai](https://ollama.ai) and install
- Open Ollama app (or run `ollama serve`)
- Pull the model: `ollama pull llama3.1:8b`

### Install jq (macOS)

```bash
brew install jq
```

---

## Setup

### 1. Navigate to project directory

```bash
cd /path/to/scratch
```

### 2. Create the SQLite database (one-time)

Import the CSV into SQLite so we can run SQL on it:

```bash
sqlite3 data.db -cmd ".mode csv" ".import Data.csv Data" ""
```

> **Note:** If `data.db` already exists and you get import errors, remove it first: `rm -f data.db` then run the import again.

### 3. Make the script executable

```bash
chmod +x run_query.sh
```

---

## How to Run

```bash
./run_query.sh "Your question here"
```

### Examples

```bash
./run_query.sh "How many patients had glaucoma?"
./run_query.sh "How many patients visited the Retina Clinic?"
./run_query.sh "List all patients with drug at right eye"
./run_query.sh "How many patients wear glasses?"
./run_query.sh "How many patients had diabetic retinopathy?"
```

---

## Step-by-Step Process

### Step 1: Intent Classification

- **Input:** User question + schema (from Description.csv) in `schema_and_instructions.txt`
- **Output:** JSON with `columns`, `filters`, and `aggregation`
- **Purpose:** Map natural language to database concepts (columns, filters, count vs list)

**Example:** *"How many patients had glaucoma?"* →  
`{"columns": ["Anonymous_Uid", "DiagnosisName"], "filters": [{"column": "DiagnosisName", "operator": "contains", "value": "Glaucoma"}], "aggregation": "count"}`

### Step 2a: Value Resolution

- **Input:** Intent from Step 1 + value resolution rules in `value_resolver_instructions.txt`
- **Output:** Same JSON structure but with filter values in storage format
- **Purpose:** Avoid wrong SQL (e.g., `WHERE DrugEye = 'right eye'` instead of `WHERE DrugEye = 1`)

**Example:** *"right eye"* → `1`, *"Retina Clinic"* → `"RETINA CLINIC"`

If the model returns prose + JSON, a Python script extracts the JSON. If extraction fails, the script falls back to using `intent.json` from Step 1.

### Step 2b: SQL Generation

- **Input:** Resolved intent + SQL rules in `sql_generator_instructions.txt`
- **Output:** A single `SELECT` statement
- **Purpose:** Turn intent into executable SQL for the Data table

**Example:** `SELECT COUNT(DISTINCT Anonymous_Uid) FROM Data WHERE DiagnosisName LIKE '%Glaucoma%';`

### Step 3: Execute

- **Input:** Generated SQL
- **Output:** Query results printed to the terminal

---

## File Structure

| File | Purpose |
|------|---------|
| **Data.csv** | The dataset (patient/visit records) |
| **Description.csv** | Metadata: column names, descriptions, examples for intent understanding |
| **schema_and_instructions.txt** | System prompt for Step 1 (intent classifier) |
| **value_resolver_instructions.txt** | System prompt for Step 2a (value resolver) |
| **sql_generator_instructions.txt** | System prompt for Step 2b (SQL generator) |
| **run_query.sh** | Main script orchestrating the full pipeline |
| **intent.json** | Temporary: Step 1 output, passed to Step 2a |
| **resolved_intent.json** | Temporary: Step 2a output, passed to Step 2b |
| **data.db** | SQLite database (Data.csv imported as table `Data`) |

---

## Example Queries

| User Question | Expected Result Type |
|---------------|----------------------|
| How many patients had glaucoma? | Single number (count) |
| How many patients visited the Retina Clinic? | Single number (count) |
| List all patients with drug at right eye | Table of rows |
| How many patients wear glasses? | Single number (count) |
| How many patients had diabetic retinopathy? | Single number (count) |
| How many had medication prescribed 4 times a day? | Single number (count) |

---

## Troubleshooting

### "Connection refused" when running

- **Cause:** Ollama is not running
- **Fix:** Start the Ollama app or run `ollama serve`

### "No data.db found"

- **Cause:** SQLite database not created
- **Fix:** Run `sqlite3 data.db -cmd ".mode csv" ".import Data.csv Data" ""`

### "Model not found" or wrong model

- **Cause:** Llama 3.1 8B not installed
- **Fix:** Run `ollama pull llama3.1:8b`

### Script returns wrong results or empty output

- **Cause:** Step 2a or 2b may have failed; script uses fallback to intent.json
- **Fix:** Check `intent.json` and `resolved_intent.json` after a run. If `resolved_intent.json` is invalid, the fallback copies `intent.json`—for many queries this still works.

### jq not found

- **Fix:** `brew install jq` (macOS)

---

## Tech Stack

- **LLM:** Llama 3.1 8B (via Ollama)
- **API:** Ollama REST API (HTTP POST to `localhost:11434/api/chat`)
- **Orchestration:** Bash (`run_query.sh`)
- **Data:** JSON (jq), SQLite (sqlite3)

---

## License

Internal use only.
