#!/bin/bash

echo "Starting Eureka Service Registry..."
cd service-registry
mvn spring-boot:run &
cd ..

sleep 15

echo "Starting Question Service..."
cd question-service
mvn spring-boot:run &
cd ..

sleep 15

echo "Starting Quiz Service..."
cd quiz-service
mvn spring-boot:run &
cd ..

sleep 15

echo "Starting API Gateway..."
cd api-gateway
mvn spring-boot:run &
cd ..

sleep 10

echo "All services started successfully..."