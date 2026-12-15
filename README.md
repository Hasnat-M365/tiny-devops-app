# Tiny DevOps App

This repository contains the work I completed for the DevOps Engineer technical assessment.

The project started with a small Python Flask application and was then containerized with Docker. I added automated testing and CI/CD with GitHub Actions, Kubernetes deployment files, health checks, autoscaling, application metrics, and a Bash script for system health monitoring.

## Application

The application is written in Python using Flask and runs on port 8080 by default.

It provides the following endpoints:

- `/` - returns the application status and version
- `/health` - provides a health check for the application
- `/metrics` - exposes Prometheus metrics including request count, error count, and request latency

## Docker

I used a multi-stage Dockerfile to separate the dependency build stage from the final runtime image.

The container uses Python 3.14 slim, runs the application as a non-root user, exposes port 8080, and includes a health check using the /health endpoint.

### Build the image

docker build -t tiny-devops-app .

### Run the container

docker run --rm -p 8080:8080 tiny-devops-app

### Run with Docker Compose

docker compose up --build

## Testing and CI/CD

I added unit tests for the main application endpoints using pytest. The CI workflow runs automatically through GitHub Actions when changes are pushed to the main branch or when a pull request is opened against main.

The pipeline performs the following checks:

- installs the development dependencies
- checks the Python code with Ruff
- runs the unit tests with pytest
- checks test coverage with a minimum requirement of 80%
- checks the Dockerfile with Hadolint
- builds the Docker image
- scans the image with Trivy for critical vulnerabilities

After the checks pass on the main branch, the workflow builds the container image for AMD64 and ARM64 and publishes it to GitHub Container Registry (GHCR).

## Kubernetes

I added Kubernetes manifests under the k8s directory to deploy and manage the application.

The deployment includes:

- a Deployment using the container image from GHCR
- a ClusterIP Service on port 8080
- liveness and readiness probes using /health
- CPU and memory requests and limits
- a non-root security context with unnecessary Linux capabilities removed
- a ConfigMap for non-sensitive application configuration
- a Horizontal Pod Autoscaler (HPA)

The HPA can scale the application from 2 to 5 replicas and uses a 50% average CPU utilization target.

Sensitive configuration is not stored in the Git repository. The Kubernetes Secret named tiny-devops-app-secret was created directly in the cluster and is referenced by the Deployment.

I also tested the Kubernetes rollout and rollback process while working on the deployment.

## System Health Monitoring

I created system_health.sh to monitor basic Linux system health.

The script checks:

- CPU usage
- memory usage
- disk usage
- system load
- top 5 processes by memory usage

CPU, memory and disk warning thresholds can be changed using command-line options. The script can also return JSON output, which makes the result easier to use with other tools.

Examples:

./system_health.sh

./system_health.sh --json

./system_health.sh --cpu 80 --mem 80 --disk 85

The script returns different exit codes depending on the result:

- 0 - HEALTHY
- 1 - WARNING
- 2 - CRITICAL

Runtime results are written to health_log.txt. Basic log rotation is included so the log file does not continue growing without a limit.

The runtime log files are excluded from Git using .gitignore.

### Running every 5 minutes

The script can be scheduled with cron. An example cron entry is:

*/5 * * * * /full/path/to/system_health.sh

This runs the health check every five minutes. The actual path should be changed to the location where the repository is stored.
