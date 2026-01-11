# mvp

A dockerized full-stack application with Rails API backend and React frontend.

The project was scaffolded using [rails-app-generator](https://github.com/alfredorico/rails-app-generator), a tool for bootstrapping Rails + React applications with Docker.

## About This Project

This repository serves as an **educational reference** for implementing common API concepts following industry best practices. It's designed for developers who want to learn how to properly structure and implement fundamental features that most production APIs require.

### What You'll Learn

The codebase demonstrates clean, well-documented implementations of:

- **JWT Authentication** - Secure token-based authentication with access and refresh tokens, proper token rotation, and secure storage patterns

More features will be added over time, each following the same principle: clear, production-ready implementations that you can study and adapt for your own projects.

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

| Command             | Description                 |
| ------------------- | --------------------------- |
| `make up`           | Start all services          |
| `make down`         | Stop all services           |
| `make restart`      | Restart all services        |
| `make console`      | Rails console               |
| `make shell`        | Bash shell in API container |
| `make migrate`      | Run database migrations     |
| `make test`         | Run Rails tests             |
| `make rspec`        | Run RSpec tests             |
| `make pg`           | PostgreSQL console          |
| `make rails <cmd>`  | Run any Rails command       |
| `make bundle <cmd>` | Run any Bundler command     |
| `make npm <cmd>`    | Run any npm command         |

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
