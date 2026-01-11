# mvp

A dockerized full-stack application with Rails API backend and React frontend.

## Tech Stack

- **Backend**: Ruby 3.4, Rails 8.1 (API mode)
- **Frontend**: Node.js 22, React, Vite
- **Database**: PostgreSQL 15
- **Containerization**: Docker & Docker Compose

## Getting Started

### Prerequisites

- Docker
- Docker Compose

### Initial Setup

1. **Run setup**:

   ```bash
   make setup
   ```

2. **Start the application**:

   ```bash
   make up
   ```

### Available Commands

| Command | Description |
|---------|-------------|
| `make up` | Start all services |
| `make down` | Stop all services |
| `make restart` | Restart all services |
| `make console` | Rails console |
| `make shell` | Bash shell in API container |
| `make migrate` | Run database migrations |
| `make test` | Run Rails tests |
| `make rspec` | Run RSpec tests |
| `make pg` | PostgreSQL console |
| `make rails <cmd>` | Run any Rails command |
| `make bundle <cmd>` | Run any Bundler command |
| `make npm <cmd>` | Run any npm command |

### URLs

- **API**: http://localhost:3000
- **Frontend**: http://localhost:5173
- **Database**: localhost:5432

## Project Structure

```
mvp/
├── mvp-api/          # Rails API application
├── mvp-web-react/          # React frontend application
├── docker-compose.yml   # Docker services configuration
└── makefile             # Development shortcuts
```
