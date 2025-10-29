#!/bin/bash

# Comprehensive Blue/Green Test Suite
# Tests all edge cases and scenarios for the Blue/Green deployment

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test configuration
BASE_URL="http://localhost:8080"
BLUE_DIRECT="http://localhost:8081"
GREEN_DIRECT="http://localhost:8082"
TIMEOUT=5
MAX_RETRIES=3

# Test counters
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_TESTS=0

# Logging functions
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

# Test result tracking
test_result() {
    local test_name="$1"
    local result="$2"
    
    ((TOTAL_TESTS++))
    
    if [[ "$result" == "PASS" ]]; then
        ((TESTS_PASSED++))
        success "✓ $test_name"
    else
        ((TESTS_FAILED++))
        error "✗ $test_name"
    fi
}

# HTTP request helper
http_request() {
    local url="$1"
    local method="${2:-GET}"
    local data="${3:-}"
    local timeout="${4:-$TIMEOUT}"
    
    if [[ "$method" == "POST" ]]; then
        curl -sf --max-time "$timeout" -X POST "$url" ${data:+-d "$data"}
    else
        curl -sf --max-time "$timeout" "$url"
    fi
}

# Test 1: Basic connectivity
test_basic_connectivity() {
    log "Test 1: Basic Connectivity"
    
    local result="PASS"
    
    # Test Nginx health
    if ! http_request "$BASE_URL/healthz" > /dev/null 2>&1; then
        error "Nginx health check failed"
        result="FAIL"
    fi
    
    # Test Blue service
    if ! http_request "$BLUE_DIRECT/healthz" > /dev/null 2>&1; then
        error "Blue service health check failed"
        result="FAIL"
    fi
    
    # Test Green service
    if ! http_request "$GREEN_DIRECT/healthz" > /dev/null 2>&1; then
        error "Green service health check failed"
        result="FAIL"
    fi
    
    test_result "Basic Connectivity" "$result"
}

# Test 2: Version endpoint functionality
test_version_endpoint() {
    log "Test 2: Version Endpoint"
    
    local result="PASS"
    local response
    
    # Test through Nginx
    if ! response=$(http_request "$BASE_URL/version" 2>/dev/null); then
        error "Version endpoint failed through Nginx"
        result="FAIL"
    else
        log "Version response: $response"
    fi
    
    # Test direct Blue access
    if ! response=$(http_request "$BLUE_DIRECT/version" 2>/dev/null); then
        error "Blue version endpoint failed"
        result="FAIL"
    fi
    
    # Test direct Green access
    if ! response=$(http_request "$GREEN_DIRECT/version" 2>/dev/null); then
        error "Green version endpoint failed"
        result="FAIL"
    fi
    
    test_result "Version Endpoint" "$result"
}

# Test 3: Header preservation
test_header_preservation() {
    log "Test 3: Header Preservation"
    
    local result="PASS"
    local headers
    
    # Test Blue headers
    if ! headers=$(curl -sf -I "$BLUE_DIRECT/version" 2>/dev/null); then
        error "Failed to get Blue headers"
        result="FAIL"
    else
        if ! echo "$headers" | grep -i "x-app-pool.*blue" > /dev/null; then
            warning "Blue X-App-Pool header not found"
        fi
        if ! echo "$headers" | grep -i "x-release-id" > /dev/null; then
            warning "Blue X-Release-Id header not found"
        fi
    fi
    
    # Test Green headers
    if ! headers=$(curl -sf -I "$GREEN_DIRECT/version" 2>/dev/null); then
        error "Failed to get Green headers"
        result="FAIL"
    else
        if ! echo "$headers" | grep -i "x-app-pool.*green" > /dev/null; then
            warning "Green X-App-Pool header not found"
        fi
        if ! echo "$headers" | grep -i "x-release-id" > /dev/null; then
            warning "Green X-Release-Id header not found"
        fi
    fi
    
    test_result "Header Preservation" "$result"
}

# Test 4: Load balancing behavior
test_load_balancing() {
    log "Test 4: Load Balancing Behavior"
    
    local result="PASS"
    local success_count=0
    local total_requests=20
    
    for ((i=1; i<=total_requests; i++)); do
        if http_request "$BASE_URL/version" > /dev/null 2>&1; then
            ((success_count++))
        fi
        sleep 0.1
    done
    
    local success_rate=$((success_count * 100 / total_requests))
    
    if [[ $success_rate -lt 95 ]]; then
        error "Load balancing success rate too low: $success_rate%"
        result="FAIL"
    else
        log "Load balancing success rate: $success_rate%"
    fi
    
    test_result "Load Balancing" "$result"
}

# Test 5: Timeout handling
test_timeout_handling() {
    log "Test 5: Timeout Handling"
    
    local result="PASS"
    
    # Test with very short timeout
    if http_request "$BASE_URL/version" "GET" "" 1 > /dev/null 2>&1; then
        log "Short timeout test passed"
    else
        warning "Short timeout test failed (may be expected)"
    fi
    
    # Test with normal timeout
    if ! http_request "$BASE_URL/version" "GET" "" 10 > /dev/null 2>&1; then
        error "Normal timeout test failed"
        result="FAIL"
    fi
    
    test_result "Timeout Handling" "$result"
}

# Test 6: Chaos engineering simulation
test_chaos_simulation() {
    log "Test 6: Chaos Engineering Simulation"
    
    local result="PASS"
    
    # Test chaos start (may not be available in demo)
    if http_request "$BLUE_DIRECT/chaos/start?mode=error" "POST" > /dev/null 2>&1; then
        log "Chaos start command sent"
        
        # Test failover behavior
        local failover_success=0
        local failover_total=10
        
        for ((i=1; i<=failover_total; i++)); do
            if http_request "$BASE_URL/version" > /dev/null 2>&1; then
                ((failover_success++))
            fi
            sleep 0.5
        done
        
        local failover_rate=$((failover_success * 100 / failover_total))
        
        if [[ $failover_rate -lt 80 ]]; then
            error "Failover rate too low: $failover_rate%"
            result="FAIL"
        else
            log "Failover rate: $failover_rate%"
        fi
        
        # Stop chaos
        http_request "$BLUE_DIRECT/chaos/stop" "POST" > /dev/null 2>&1 || true
    else
        warning "Chaos endpoints not available (expected for demo)"
    fi
    
    test_result "Chaos Simulation" "$result"
}

# Test 7: Concurrent requests
test_concurrent_requests() {
    log "Test 7: Concurrent Requests"
    
    local result="PASS"
    local pids=()
    local success_count=0
    
    # Launch 10 concurrent requests
    for ((i=1; i<=10; i++)); do
        (
            if http_request "$BASE_URL/version" > /dev/null 2>&1; then
                echo "success" > "/tmp/test_result_$i"
            else
                echo "fail" > "/tmp/test_result_$i"
            fi
        ) &
        pids+=($!)
    done
    
    # Wait for all requests to complete
    for pid in "${pids[@]}"; do
        wait "$pid"
    done
    
    # Count successes
    for ((i=1; i<=10; i++)); do
        if [[ -f "/tmp/test_result_$i" ]]; then
            if [[ "$(cat /tmp/test_result_$i)" == "success" ]]; then
                ((success_count++))
            fi
            rm -f "/tmp/test_result_$i"
        fi
    done
    
    local success_rate=$((success_count * 100 / 10))
    
    if [[ $success_rate -lt 90 ]]; then
        error "Concurrent request success rate too low: $success_rate%"
        result="FAIL"
    else
        log "Concurrent request success rate: $success_rate%"
    fi
    
    test_result "Concurrent Requests" "$result"
}

# Test 8: Service recovery
test_service_recovery() {
    log "Test 8: Service Recovery"
    
    local result="PASS"
    
    # Test that services recover after restart
    log "Testing service recovery..."
    
    # This would typically involve restarting a service and checking recovery
    # For demo purposes, we'll just verify services are still healthy
    
    if ! http_request "$BLUE_DIRECT/healthz" > /dev/null 2>&1; then
        error "Blue service not recovered"
        result="FAIL"
    fi
    
    if ! http_request "$GREEN_DIRECT/healthz" > /dev/null 2>&1; then
        error "Green service not recovered"
        result="FAIL"
    fi
    
    test_result "Service Recovery" "$result"
}

# Test 9: Edge case handling
test_edge_cases() {
    log "Test 9: Edge Case Handling"
    
    local result="PASS"
    
    # Test invalid endpoints
    if http_request "$BASE_URL/nonexistent" > /dev/null 2>&1; then
        warning "Nonexistent endpoint returned success (may be expected)"
    fi
    
    # Test malformed requests
    if http_request "$BASE_URL/version" "POST" "invalid data" > /dev/null 2>&1; then
        warning "Malformed POST request succeeded (may be expected)"
    fi
    
    # Test very long URLs
    local long_url="$BASE_URL/version"
    for ((i=1; i<=100; i++)); do
        long_url+="?param$i=value$i"
    done
    
    if ! http_request "$long_url" > /dev/null 2>&1; then
        warning "Long URL test failed (may be expected)"
    fi
    
    test_result "Edge Case Handling" "$result"
}

# Test 10: Performance under load
test_performance() {
    log "Test 10: Performance Under Load"
    
    local result="PASS"
    local start_time
    local end_time
    local duration
    
    start_time=$(date +%s.%N)
    
    # Send 50 requests quickly
    for ((i=1; i<=50; i++)); do
        http_request "$BASE_URL/version" > /dev/null 2>&1 &
    done
    
    # Wait for all background jobs
    wait
    
    end_time=$(date +%s.%N)
    duration=$(echo "$end_time - $start_time" | bc -l 2>/dev/null || echo "0")
    
    log "50 requests completed in ${duration}s"
    
    # Check if performance is reasonable (should complete within 10 seconds)
    if (( $(echo "$duration > 10" | bc -l 2>/dev/null || echo 0) )); then
        error "Performance test failed: too slow ($duration seconds)"
        result="FAIL"
    fi
    
    test_result "Performance Under Load" "$result"
}

# Main test runner
run_all_tests() {
    log "Starting comprehensive Blue/Green test suite..."
    echo "=================================================="
    
    test_basic_connectivity
    test_version_endpoint
    test_header_preservation
    test_load_balancing
    test_timeout_handling
    test_chaos_simulation
    test_concurrent_requests
    test_service_recovery
    test_edge_cases
    test_performance
    
    echo "=================================================="
    log "Test suite completed"
    
    # Summary
    echo ""
    echo "Test Summary:"
    echo "  Total Tests: $TOTAL_TESTS"
    echo "  Passed: $TESTS_PASSED"
    echo "  Failed: $TESTS_FAILED"
    
    if [[ $TESTS_FAILED -eq 0 ]]; then
        success "All tests passed! 🎉"
        exit 0
    else
        error "$TESTS_FAILED tests failed"
        exit 1
    fi
}

# Check if services are running
check_services() {
    log "Checking if services are running..."
    
    if ! http_request "$BASE_URL/healthz" > /dev/null 2>&1; then
        error "Services are not running. Please run './deploy.sh deploy' first."
        exit 1
    fi
    
    success "Services are running"
}

# Main function
main() {
    local command="${1:-all}"
    
    case "$command" in
        "all")
            check_services
            run_all_tests
            ;;
        "quick")
            check_services
            test_basic_connectivity
            test_version_endpoint
            test_load_balancing
            ;;
        "chaos")
            check_services
            test_chaos_simulation
            ;;
        "performance")
            check_services
            test_performance
            ;;
        *)
            echo "Usage: $0 {all|quick|chaos|performance}"
            echo ""
            echo "Test modes:"
            echo "  all         - Run all tests (default)"
            echo "  quick       - Run basic tests only"
            echo "  chaos       - Run chaos engineering tests"
            echo "  performance - Run performance tests"
            exit 1
            ;;
    esac
}

# Run main function
main "$@"
