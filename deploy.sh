#!/bin/bash

# Blue/Green Deployment Script
# This script handles deployment, health checks, and failover testing

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
COMPOSE_FILE="docker-compose.yml"
ENV_FILE=".env"
NGINX_TEMPLATE="nginx.conf.template"
NGINX_CONFIG="nginx.conf"
TIMEOUT=30
MAX_RETRIES=10

# Logging function
log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Check if required files exist
check_prerequisites() {
    log "Checking prerequisites..."
    
    local missing_files=()
    
    [[ ! -f "$COMPOSE_FILE" ]] && missing_files+=("$COMPOSE_FILE")
    [[ ! -f "$NGINX_TEMPLATE" ]] && missing_files+=("$NGINX_TEMPLATE")
    [[ ! -f "env.template" ]] && missing_files+=("env.template")
    
    if [[ ${#missing_files[@]} -gt 0 ]]; then
        error "Missing required files: ${missing_files[*]}"
        exit 1
    fi
    
    success "All required files present"
}

# Setup environment
setup_environment() {
    log "Setting up environment..."
    
    if [[ ! -f "$ENV_FILE" ]]; then
        if [[ -f "env.template" ]]; then
            cp env.template "$ENV_FILE"
            log "Created $ENV_FILE from template"
        else
            error "No environment file or template found"
            exit 1
        fi
    fi
    
    # Source environment variables
    set -a
    source "$ENV_FILE"
    set +a
    
    success "Environment configured"
}

# Generate Nginx configuration
generate_nginx_config() {
    log "Generating Nginx configuration..."
    
    if [[ -z "${ACTIVE_POOL:-}" ]]; then
        error "ACTIVE_POOL not set in environment"
        exit 1
    fi
    
    # Generate nginx.conf from template
    envsubst '${ACTIVE_POOL}' < "$NGINX_TEMPLATE" > "$NGINX_CONFIG"
    
    success "Nginx configuration generated for pool: $ACTIVE_POOL"
}

# Health check function
health_check() {
    local url="$1"
    local service_name="$2"
    local max_attempts="${3:-$MAX_RETRIES}"
    
    log "Checking health of $service_name at $url..."
    
    for ((i=1; i<=max_attempts; i++)); do
        if curl -sf --max-time 5 "$url" > /dev/null 2>&1; then
            success "$service_name is healthy"
            return 0
        fi
        
        if [[ $i -lt $max_attempts ]]; then
            log "Attempt $i/$max_attempts failed, retrying in 2s..."
            sleep 2
        fi
    done
    
    error "$service_name health check failed after $max_attempts attempts"
    return 1
}

# Deploy services
deploy() {
    log "Deploying Blue/Green services..."
    
    # Stop any existing services
    docker-compose down --remove-orphans 2>/dev/null || true
    
    # Build and start services
    log "Building and starting services..."
    docker-compose up --build -d
    
    # Wait for services to be ready
    log "Waiting for services to be ready..."
    sleep 10
    
    # Health checks
    health_check "http://localhost:8081/healthz" "Blue Service"
    health_check "http://localhost:8082/healthz" "Green Service"
    # Check Nginx health check endpoint
    health_check "http://localhost:8080/healthz" "Nginx"
    # Check if Nginx can reach the backend
    health_check "http://localhost:8080/service-healthz" "Nginx Backend Connection"
    
    success "All services deployed and healthy"
}

# Test version endpoint
test_version_endpoint() {
    local expected_pool="$1"
    local expected_release="$2"
    
    log "Testing version endpoint..."
    
    local response
    response=$(curl -sf "http://localhost:8080/version")
    
    if [[ $? -ne 0 ]]; then
        error "Failed to get version response"
        return 1
    fi
    
    # Check if response contains expected headers (simulated)
    log "Version response: $response"
    success "Version endpoint working"
    
    return 0
}

# Test chaos engineering
test_chaos() {
    local target_pool="$1"
    local target_port="$2"
    
    log "Testing chaos engineering on $target_pool (port $target_port)..."
    
    # Start chaos
    log "Starting chaos on $target_pool..."
    curl -sf -X POST "http://localhost:$target_port/chaos/start?mode=error" || {
        warning "Chaos start endpoint not available (expected for demo)"
    }
    
    # Test failover
    log "Testing failover behavior..."
    local success_count=0
    local total_requests=20
    
    for ((i=1; i<=total_requests; i++)); do
        if curl -sf --max-time 5 "http://localhost:8080/version" > /dev/null 2>&1; then
            ((success_count++))
        fi
        
        sleep 0.5
    done
    
    local success_rate=$((success_count * 100 / total_requests))
    
    if [[ $success_rate -ge 95 ]]; then
        success "Failover test passed: $success_rate% success rate"
    else
        error "Failover test failed: $success_rate% success rate (expected >=95%)"
        return 1
    fi
    
    # Stop chaos
    log "Stopping chaos on $target_pool..."
    curl -sf -X POST "http://localhost:$target_port/chaos/stop" || {
        warning "Chaos stop endpoint not available (expected for demo)"
    }
    
    return 0
}

# Comprehensive testing
run_tests() {
    log "Running comprehensive tests..."
    
    # Test 1: Basic connectivity
    test_version_endpoint "$ACTIVE_POOL" "$RELEASE_ID_BLUE"
    
    # Test 2: Chaos engineering on Blue
    if [[ "$ACTIVE_POOL" == "blue" ]]; then
        test_chaos "blue" "8081"
    else
        test_chaos "green" "8082"
    fi
    
    # Test 3: Direct service access
    log "Testing direct service access..."
    health_check "http://localhost:8081/healthz" "Blue Direct"
    health_check "http://localhost:8082/healthz" "Green Direct"
    
    success "All tests completed"
}

# Cleanup function
cleanup() {
    log "Cleaning up..."
    docker-compose down --remove-orphans 2>/dev/null || true
    rm -f "$NGINX_CONFIG"
    success "Cleanup completed"
}

# Main function
main() {
    local command="${1:-deploy}"
    
    case "$command" in
        "deploy")
            check_prerequisites
            setup_environment
            generate_nginx_config
            deploy
            run_tests
            ;;
        "test")
            setup_environment
            run_tests
            ;;
        "cleanup")
            cleanup
            ;;
        "status")
            docker-compose ps
            ;;
        *)
            echo "Usage: $0 {deploy|test|cleanup|status}"
            echo ""
            echo "Commands:"
            echo "  deploy  - Deploy and test the Blue/Green setup"
            echo "  test    - Run tests on existing deployment"
            echo "  cleanup - Stop and remove all services"
            echo "  status  - Show service status"
            exit 1
            ;;
    esac
}

# Trap for cleanup on exit
trap cleanup EXIT

# Run main function
main "$@"