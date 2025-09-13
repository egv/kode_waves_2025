# iOS Foundation Models Framework Guide

## Обзор

Foundation Models Framework — новый фреймворк Apple для запуска языковых моделей прямо на устройстве, представленный в iOS 18 (beta). Обеспечивает полную приватность и нулевую задержку сети.

## Требования

- **iOS 18.0+** (beta)
- **Xcode 16.0+** (beta)
- **Устройства**: iPhone 15 Pro и новее (с A17 Pro чипом)
- **Память**: минимум 6GB RAM

## Основные возможности

### 1. Простая генерация текста

```swift
import FoundationModels

let session = LanguageModelSession()
let response = try await session.generate(prompt: "Объясни квантовую физику простыми словами")
print(response)
```

### 2. Streaming генерация

```swift
let stream = try await session.streamResponse(to: prompt)
for try await partial in stream {
    // Обновляем UI с частичным результатом
    updateUI(with: partial.content)
}
```

### 3. Структурированная генерация с @Generable

```swift
@Generable
struct ProductReview {
    @Guide(description: "Оценка от 1 до 5")
    let rating: Int
    
    @Guide(description: "Краткое резюме отзыва")
    let summary: String
    
    @Guide(.count(3...5), description: "Основные плюсы")
    let pros: [String]
    
    @Guide(.count(1...3), description: "Основные минусы")  
    let cons: [String]
}

let review = try await session.respond(
    to: "Проанализируй отзыв: \(userReview)",
    generating: ProductReview.self
)
```

## Архитектура модели

### Параметры модели
- **Размер**: ~3B параметров
- **Квантизация**: 2-bit и 4-bit веса
- **Контекст**: до 16K токенов
- **Скорость**: 30-70 токенов/сек на A17 Pro

### Оптимизации
- **Grouped-query attention (GQA)**: уменьшение KV cache на 75%
- **Shared KV cache**: переиспользование между запросами
- **LoRA адаптеры**: для специализации под задачи
- **Speculative decoding**: ускорение генерации в 2-5 раз

## Лучшие практики

### 1. Проверка доступности

```swift
guard SystemLanguageModel.default.availability == .available else {
    // Fallback на альтернативное решение
    return
}
```

### 2. Обработка ошибок

```swift
do {
    let result = try await session.generate(prompt: prompt)
} catch LanguageModelError.modelNotAvailable {
    // Модель недоступна на устройстве
} catch LanguageModelError.contextLengthExceeded {
    // Превышен лимит контекста
} catch {
    // Другие ошибки
}
```

### 3. Оптимизация производительности

```swift
// Переиспользуйте сессию для множественных запросов
class AIService {
    private let session = LanguageModelSession()
    
    func generateMultiple(prompts: [String]) async throws -> [String] {
        return try await withTaskGroup(of: String.self) { group in
            for prompt in prompts {
                group.addTask {
                    try await self.session.generate(prompt: prompt)
                }
            }
            
            var results: [String] = []
            for try await result in group {
                results.append(result)
            }
            return results
        }
    }
}
```

### 4. Кастомизация генерации

```swift
let config = GenerationConfig(
    maxTokens: 500,
    temperature: 0.7,  // 0.0 - детерминированно, 1.0 - креативно
    topP: 0.9,         // nucleus sampling
    topK: 40,          // ограничение словаря
    repetitionPenalty: 1.1,
    stopSequences: ["END", "\n\n"]
)

let result = try await session.generate(
    prompt: prompt,
    config: config
)
```

## Примеры использования

### Суммаризация текста

```swift
func summarizeArticle(_ article: String) async throws -> String {
    let prompt = """
    Суммаризируй следующую статью в 3-5 предложениях:
    
    \(article)
    
    Резюме:
    """
    
    return try await session.generate(prompt: prompt)
}
```

### Извлечение информации

```swift
@Generable
struct ContactInfo {
    let name: String?
    let email: String?
    let phone: String?
    let address: String?
}

func extractContactInfo(from text: String) async throws -> ContactInfo {
    return try await session.respond(
        to: "Извлеки контактную информацию из текста: \(text)",
        generating: ContactInfo.self
    )
}
```

### Классификация

```swift
@Generable
enum ContentCategory: String, CaseIterable {
    case technology = "технологии"
    case business = "бизнес"
    case entertainment = "развлечения"
    case sports = "спорт"
    case science = "наука"
}

func classifyContent(_ content: String) async throws -> ContentCategory {
    return try await session.respond(
        to: "Определи категорию текста: \(content)",
        generating: ContentCategory.self
    )
}
```

## Интеграция с Core ML

Foundation Models можно комбинировать с Core ML для мультимодальных задач:

```swift
import CoreML
import Vision
import FoundationModels

class MultimodalAnalyzer {
    private let imageClassifier: VNCoreMLModel
    private let textSession = LanguageModelSession()
    
    func analyzeImageWithDescription(
        image: UIImage,
        userQuestion: String
    ) async throws -> String {
        // 1. Классифицируем изображение с Core ML
        let imageResults = try await classifyImage(image)
        
        // 2. Генерируем описание с Foundation Models
        let prompt = """
        На изображении обнаружены: \(imageResults.joined(separator: ", "))
        Вопрос пользователя: \(userQuestion)
        Ответ:
        """
        
        return try await textSession.generate(prompt: prompt)
    }
}
```

## Метрики производительности

| Операция | iPhone 15 Pro | iPhone 16 Pro | iPad Pro M4 |
|----------|---------------|---------------|-------------|
| Первый токен | 120ms | 95ms | 70ms |
| Скорость генерации | 45 tok/s | 54 tok/s | 72 tok/s |
| Память | 1.2GB | 1.2GB | 1.2GB |
| Батарея/час | <2% | <2% | <1% |

## Privacy & Security

### Гарантии приватности
- ✅ Все вычисления на устройстве
- ✅ Нет передачи данных в облако
- ✅ Модель зашифрована в покое
- ✅ Secure Enclave для ключей
- ✅ Automatic memory wiping

### Compliance
- GDPR compliant by design
- CCPA compliant
- HIPAA eligible (с дополнительными мерами)

## Troubleshooting

### Модель недоступна
```swift
if SystemLanguageModel.default.availability == .notSupported {
    // Устройство не поддерживает Foundation Models
    // Используйте альтернативное решение
}
```

### Нехватка памяти
```swift
// Уменьшите размер контекста
let config = GenerationConfig(maxTokens: 100)
```

### Медленная генерация
```swift
// Используйте меньшую температуру для ускорения
let config = GenerationConfig(temperature: 0.3)
```

## Дополнительные ресурсы

- [Apple Developer Documentation](https://developer.apple.com/documentation/foundationmodels)
- [WWDC 2025 Session](https://developer.apple.com/videos/play/wwdc2025/286/)
- [Sample Code](https://github.com/apple/foundation-models-examples)
- [Performance Guidelines](https://developer.apple.com/documentation/foundationmodels/performance)

## FAQ

**Q: Какие языки поддерживаются?**
A: Английский, испанский, французский, немецкий, итальянский, португальский, русский, китайский, японский, корейский.

**Q: Можно ли fine-tune модель?**
A: Нет, но можно использовать LoRA адаптеры для специализации.

**Q: Работает ли offline?**
A: Да, полностью offline после первой загрузки модели.

**Q: Размер модели на диске?**
A: Около 1.5GB в сжатом виде.
