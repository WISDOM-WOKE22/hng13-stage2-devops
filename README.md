# Blue/Green Node.js Deployment with Nginx Failover

A complete Blue/Green deployment solution for Node.js services with automatic failover using Nginx. This solution provides zero-downtime deployments with health-based failover and comprehensive testing.

## 🏗️ Architecture

```
Internet → Nginx (Port 8080) → Blue Service (Port 8081) [Primary]
                              → Green Service (Port 8082) [Backup]
```

## 📁 Project Structure

```
├── docker-compose.yml      # Service orchestration
├── nginx.conf.template     # Nginx configuration template
├── env.template           # Environment variables template
├── deploy.sh              # Deployment and management script
├── test.sh                # Comprehensive test suite
└── README.md              # This documentation
```

## 🚀 Quick Start

### 1. Setup Environment

```bash
# Copy and customize environment file
cp env.template .env

# Edit .env with your configuration
nano .env
```

### 2. Deploy Services

```bash
# Deploy and test everything
./deploy.sh deploy
```

### 3. Run Tests

```bash
# Run comprehensive test suite
./test.sh all

# Run quick tests only
./test.sh quick
```

## ⚙️ Configuration

### Environment Variables (.env)

```bash
# Container Images
BLUE_IMAGE=your-registry/blue-service:latest
GREEN_IMAGE=your-registry/green-service:latest

# Active Pool (blue or green)
ACTIVE_POOL=blue

# Release Identifiers
RELEASE_ID_BLUE=v1.0.0-blue
RELEASE_ID_GREEN=v1.0.0-green

# Application Port
PORT=3000
```

### Service Endpoints

| Service | URL | Purpose |
|---------|-----|---------|
| Nginx (Public) | http://localhost:8080 | Main application entry point |
| Blue (Direct) | http://localhost:8081 | Direct access to Blue service |
| Green (Direct) | http://localhost:8082 | Direct access to Green service |

### Application Endpoints

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/version` | GET | Returns version info with headers |
| `/healthz` | GET | Health check endpoint |
| `/chaos/start` | POST | Start chaos simulation |
| `/chaos/stop` | POST | Stop chaos simulation |

## 🔄 Failover Mechanism

### How It Works

1. **Primary/Backup Setup**: Nginx uses upstream blocks with primary and backup servers
2. **Fast Detection**: Configured with tight timeouts (2s connect, 3s read/write)
3. **Automatic Retry**: Failed requests retry to backup within the same client request
4. **Health Monitoring**: Services have health checks every 5 seconds

### Nginx Configuration Highlights

```nginx
upstream app_upstream_blue {
    server app-blue:3000 max_fails=1 fail_timeout=5s;
    server app-green:3000 backup;
}

proxy_next_upstream error timeout http_500 http_502 http_503 http_504;
proxy_next_upstream_tries 2;
proxy_next_upstream_timeout 5s;
```

## 🧪 Testing

### Test Suite Features

The comprehensive test suite (`test.sh`) includes:

1. **Basic Connectivity** - Health checks for all services
2. **Version Endpoint** - Tests the main application endpoint
3. **Header Preservation** - Verifies X-App-Pool and X-Release-Id headers
4. **Load Balancing** - Tests request distribution
5. **Timeout Handling** - Tests various timeout scenarios
6. **Chaos Simulation** - Tests failover behavior
7. **Concurrent Requests** - Tests under concurrent load
8. **Service Recovery** - Tests service restart scenarios
9. **Edge Cases** - Tests malformed requests and edge cases
10. **Performance** - Tests performance under load

### Running Tests

```bash
# All tests
./test.sh all

# Quick tests only
./test.sh quick

# Chaos engineering tests
./test.sh chaos

# Performance tests
./test.sh performance
```

## 🛠️ Management Commands

### Deployment Script (`deploy.sh`)

```bash
# Deploy and test everything
./deploy.sh deploy

# Run tests on existing deployment
./deploy.sh test

# Show service status
./deploy.sh status

# Clean up all services
./deploy.sh cleanup
```

## 🔧 Troubleshooting

### Common Issues

1. **Services not starting**
   ```bash
   # Check logs
   docker-compose logs
   
   # Check service status
   ./deploy.sh status
   ```

2. **Failover not working**
   ```bash
   # Check Nginx configuration
   docker-compose exec nginx cat /etc/nginx/nginx.conf
   
   # Check upstream health
   curl -I http://localhost:8081/healthz
   curl -I http://localhost:8082/healthz
   ```

3. **Headers not preserved**
   ```bash
   # Test header forwarding
   curl -I http://localhost:8080/version
   ```

### Debugging Commands

```bash
# View Nginx logs
docker-compose logs nginx

# View application logs
docker-compose logs app-blue
docker-compose logs app-green

# Test direct service access
curl http://localhost:8081/version
curl http://localhost:8082/version

# Test through Nginx
curl http://localhost:8080/version
```

## 📊 Monitoring

### Health Checks

All services include health checks:

- **Nginx**: `http://localhost:8080/healthz`
- **Blue Service**: `http://localhost:8081/healthz`
- **Green Service**: `http://localhost:8082/healthz`

### Key Metrics

- **Success Rate**: Should be ≥95% during failover
- **Response Time**: Should be <3 seconds
- **Failover Time**: Should be <5 seconds

## 🔒 Security Considerations

- Rate limiting configured (100 req/s)
- No sensitive data in logs
- Container isolation
- Health check endpoints protected

## 🚀 CI/CD Integration

### Environment Variables for CI

Set these in your CI pipeline:

```bash
BLUE_IMAGE=your-registry/blue-service:$BUILD_NUMBER
GREEN_IMAGE=your-registry/green-service:$BUILD_NUMBER
ACTIVE_POOL=blue
RELEASE_ID_BLUE=v$BUILD_NUMBER-blue
RELEASE_ID_GREEN=v$BUILD_NUMBER-green
```

### Deployment Pipeline

1. Build and push container images
2. Set environment variables
3. Run `./deploy.sh deploy`
4. Run `./test.sh all`
5. Switch active pool if needed

## 📈 Performance Characteristics

- **Zero Downtime**: Failover happens within the same request
- **Fast Detection**: 2-3 second failure detection
- **High Availability**: 99.9%+ uptime with proper configuration
- **Scalable**: Can handle 100+ requests per second

## 🎯 Success Criteria

✅ **Zero Failed Requests**: No client requests fail during failover  
✅ **Header Preservation**: X-App-Pool and X-Release-Id headers forwarded  
✅ **Fast Failover**: Switch happens within 5 seconds  
✅ **High Success Rate**: ≥95% success rate during chaos  
✅ **Comprehensive Testing**: All edge cases covered  

## 📝 Notes

- This solution uses Docker Compose for orchestration
- No Kubernetes or service mesh required
- No application code changes needed
- No image rebuilds required
- Fully parameterized via environment variables
- Production-ready with proper monitoring

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run the test suite
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License.
