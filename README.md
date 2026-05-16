# 🧩 Quiz App — Spring Boot Microservices

A fully distributed Quiz Application built with **Spring Boot** and **Spring Cloud**, demonstrating core microservices concepts: service discovery, inter-service communication via Feign, and API routing through a gateway.

---

## 📐 Architecture Overview

```
Client
  │
  ▼
┌─────────────────────────┐
│   API Gateway  (:8765)  │   ← Single entry point for all requests
└────────────┬────────────┘
             │  routes via load-balanced URI
    ┌────────┴────────┐
    │                 │
    ▼                 ▼
┌───────────┐   ┌────────────────┐
│Quiz Service│   │Question Service│
│  (:8090)  │   │  (random port) │
└─────┬─────┘   └───────┬────────┘
      │   OpenFeign RPC  │
      └──────────────────┘
             ▲
             │  registers & discovers
┌────────────┴────────────────┐
│  Service Registry  (:8761)  │   ← Eureka Server
└─────────────────────────────┘
```

---

## 🧩 Services

| Service | Port | Role |
|---|---|---|
| `service-registry` | `8761` | Eureka Server — service discovery hub |
| `question-service` | dynamic | Manages question bank, scoring |
| `quiz-service` | `8090` | Orchestrates quiz creation & submission |
| `api-gateway` | `8765` | Spring Cloud Gateway — single client entry point |

---

## 🔑 Core Concepts Demonstrated

### 1. Service Discovery (Eureka)
Every service registers itself with the Eureka Server on startup. The `quiz-service` looks up `QUESTION-SERVICE` by name at runtime — no hard-coded URLs needed.

```properties
# service-registry/application.properties
spring.application.name=service-registry
server.port=8761
eureka.client.register-with-eureka=false   # it IS the registry
eureka.client.fetch-registry=false
```

### 2. OpenFeign — Declarative HTTP Client
The `quiz-service` talks to `question-service` using a Feign interface. Feign generates the HTTP client automatically from the interface definition.

```java
// quiz-service: QuizInterface.java
@FeignClient("QUESTION-SERVICE")          // name matches Eureka registration
public interface QuizInterface {

    @GetMapping("question/generate")
    ResponseEntity<List<Integer>> getQuestionsForQuiz(
            @RequestParam String categoryName,
            @RequestParam Integer numQuestions);

    @PostMapping("question/getQuestions")
    ResponseEntity<List<QuestionWrapper>> getQuestionsFromId(
            @RequestBody List<Integer> questions);

    @PostMapping("question/getScore")
    ResponseEntity<Integer> getScore(@RequestBody List<Response> responses);
}
```

Enabled at application startup with:
```java
@SpringBootApplication
@EnableFeignClients                        // activates all @FeignClient interfaces
public class QuizServiceApplication { ... }
```

### 3. API Gateway (Spring Cloud Gateway)
All client traffic enters through the gateway. Routes are configured to load-balance across available instances.

```properties
# api-gateway/application.properties
server.port=8765

spring.cloud.gateway.server.webflux.routes[0].id=quiz-service
spring.cloud.gateway.server.webflux.routes[0].uri=lb://QUIZ-SERVICE   # lb = load-balanced
spring.cloud.gateway.server.webflux.routes[0].predicates[0]=Path=/quiz-service/**
spring.cloud.gateway.server.webflux.routes[0].filters[0]=StripPrefix=1
```

---

## 📦 Data Models

### `Question` (question-service)
```java
@Entity
public class Question {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Integer id;
    private String questionTitle;
    private String option1, option2, option3, option4;
    private String rightAnswer;
    private String difficultyLevel;
    private String category;
}
```

### `Quiz` (quiz-service)
```java
@Entity
public class Quiz {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Integer id;
    private String title;

    @ElementCollection                     // stores question IDs as a joined table
    private List<Integer> questionIds;
}
```

### `QuestionWrapper` (both services)
A sanitized DTO sent to users during a quiz — **excludes** the `rightAnswer` field to prevent cheating:
```java
public class QuestionWrapper {
    private Integer id;
    private String questionTitle;
    private String option1, option2, option3, option4;
    // rightAnswer intentionally omitted
}
```

---

## 🌐 REST API Reference

### Question Service — `http://localhost:8765/quiz-service/question/...`

| Method | Endpoint | Description |
|---|---|---|
| `GET` | `/question/allQuestions` | Fetch all questions |
| `GET` | `/question/category/{category}` | Get questions by category |
| `POST` | `/question/add` | Add a new question |
| `GET` | `/question/generate?categoryName=&numQuestions=` | Get random question IDs for a quiz |
| `POST` | `/question/getQuestions` | Get question details by list of IDs |
| `POST` | `/question/getScore` | Calculate score from submitted answers |

### Quiz Service — `http://localhost:8765/quiz-service/quiz/...`

| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/quiz/create` | Create a new quiz (category + number of questions) |
| `GET` | `/quiz/get/{id}` | Retrieve all questions for a quiz |
| `POST` | `/quiz/submit/{id}` | Submit answers and get final score |

---

## ⚙️ Key Service Logic

### Creating a Quiz (`QuizService.java`)
```java
public ResponseEntity<String> createQuiz(String category, int numQ, String title) {
    // 1. Ask question-service for random question IDs via Feign
    List<Integer> questions = quizInterface.getQuestionsForQuiz(category, numQ).getBody();

    // 2. Persist the Quiz with those IDs (no question data, just references)
    Quiz quiz = new Quiz();
    quiz.setTitle(title);
    quiz.setQuestionIds(questions);
    quizDao.save(quiz);

    return new ResponseEntity<>("Success", HttpStatus.CREATED);
}
```

### Random Question Selection (`QuestionDao.java`)
```java
// Native SQL query — randomly picks N question IDs from a given category
@Query(value = "SELECT q.id FROM question q WHERE q.category = :category ORDER BY RANDOM() LIMIT :numQ",
       nativeQuery = true)
List<Integer> findRandomQuestionsByCategory(String category, int numQ);
```

### Scoring (`QuestionService.java`)
```java
public ResponseEntity<Integer> getScore(List<Response> responses) {
    int right = 0;
    for (Response response : responses) {
        Question question = questionDao.findById(response.getId()).get();
        if (response.getResponse().equals(question.getRightAnswer())) {
            right++;
        }
    }
    return new ResponseEntity<>(right, HttpStatus.OK);
}
```

---

## 🗄️ Database Setup

Both `question-service` and `quiz-service` use **PostgreSQL**. Create two databases before starting:

```sql
CREATE DATABASE questiondb;
CREATE DATABASE quizdb;
```

Default credentials (update `application.properties` as needed):
- **Username:** `postgres`
- **Password:** `12345`
- **Host:** `localhost:5432`

---

## 🚀 Running the Project

> **Start order matters** — Eureka must be up before other services register.

### Option 1 — Shell Script (Linux/macOS)
```bash
chmod +x start-services.sh
./start-services.sh
```

### Option 2 — Manual (Windows / any OS)

Run each command in a **separate terminal**, in order:

```bash
# 1. Service Registry (Eureka)
cd service-registry
mvn spring-boot:run

# 2. Question Service
cd question-service
mvn spring-boot:run

# 3. Quiz Service
cd quiz-service
mvn spring-boot:run

# 4. API Gateway
cd api-gateway
mvn spring-boot:run
```

Once all services are running:
- **Eureka Dashboard:** http://localhost:8761
- **API Gateway:** http://localhost:8765

---

## 🛠️ Tech Stack

| Technology | Purpose |
|---|---|
| Java 17+ | Programming language |
| Spring Boot | Microservice framework |
| Spring Cloud Netflix Eureka | Service discovery & registry |
| Spring Cloud OpenFeign | Declarative inter-service REST client |
| Spring Cloud Gateway | API gateway & routing |
| Spring Data JPA | ORM and database access |
| PostgreSQL | Relational database |
| Lombok | Boilerplate reduction (`@Data`) |
| Maven | Build tool |

---

## 📁 Project Structure

```
quiz_app_microservice/
├── service-registry/       # Eureka Server
├── question-service/       # Question CRUD + scoring logic
│   └── src/main/java/com/amith/questionservice/
│       ├── controller/     # REST endpoints
│       ├── service/        # Business logic
│       ├── dao/            # JPA Repository
│       └── model/          # Question, QuestionWrapper, Response
├── quiz-service/           # Quiz orchestration
│   └── src/main/java/com/amith/quizservice/
│       ├── controller/     # REST endpoints
│       ├── service/        # Business logic
│       ├── dao/            # JPA Repository + QuestionWrapper DTO
│       ├── feign/          # OpenFeign client interface
│       └── model/          # Quiz, QuizDto, Response
├── api-gateway/            # Spring Cloud Gateway
└── start-services.sh       # Convenience startup script
```
