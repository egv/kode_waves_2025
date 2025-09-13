import Foundation
import CoreML
import NaturalLanguage
import Vision

// MARK: - Суммаризация профиля пользователя без облака
// Практический кейс #1 из презентации

struct UserInteraction {
    let timestamp: Date
    let type: InteractionType
    let textContent: String?
    let category: String?
    let sentiment: Double?
    let duration: TimeInterval?
}

enum InteractionType {
    case viewedProduct
    case searchQuery
    case readArticle
    case watchedVideo
    case addedToCart
    case leftReview
}

struct UserProfile {
    let interests: [String]
    let sentimentTrend: SentimentTrend
    let engagementPattern: EngagementPattern
    let preferredCategories: [String: Double]
    let processingLocation: String = "on-device"
    let privacyLevel: String = "maximum"
}

enum SentimentTrend {
    case positive
    case neutral
    case negative
    case improving
    case declining
}

struct EngagementPattern {
    let peakHours: [Int]
    let averageSessionDuration: TimeInterval
    let interactionFrequency: Double
    let preferredContentType: String
}

class PrivacyPreservingProfiler {
    // Модель для анализа настроений (Core ML)
    private var sentimentModel: NLModel?
    private let behaviorAnalyzer = BehaviorPatternAnalyzer()
    
    init() {
        // Загружаем локальную модель для анализа настроений
        loadSentimentModel()
    }
    
    private func loadSentimentModel() {
        // Используем встроенную модель NaturalLanguage для sentiment
        // В реальном приложении здесь может быть кастомная Core ML модель
        if let modelURL = Bundle.main.url(forResource: "SentimentAnalyzer", withExtension: "mlmodelc") {
            do {
                let mlModel = try MLModel(contentsOf: modelURL)
                sentimentModel = try NLModel(mlModel: mlModel)
            } catch {
                print("Используем встроенную модель sentiment")
                // Fallback на встроенную модель
            }
        }
    }
    
    // MARK: - Главная функция анализа профиля
    func analyzeUserInterests(from interactions: [UserInteraction]) -> UserProfile {
        // ВСЕ обработки происходят на устройстве
        let textData = interactions.compactMap { $0.textContent }
        let sentiments = textData.map { analyzeSentiment($0) }
        
        // Извлекаем темы используя NL framework
        let topics = extractTopics(from: textData)
        
        // Анализируем категории и частоту
        let categoryFrequency = analyzeCategoryFrequency(interactions)
        
        // Определяем паттерны поведения
        let engagementPattern = behaviorAnalyzer.detectPattern(interactions)
        
        // Генерируем профиль без сетевых вызовов
        return UserProfile(
            interests: Array(topics.sorted { $0.value > $1.value }.prefix(5).map { $0.key }),
            sentimentTrend: calculateSentimentTrend(sentiments),
            engagementPattern: engagementPattern,
            preferredCategories: categoryFrequency
        )
    }
    
    // MARK: - Анализ настроений
    private func analyzeSentiment(_ text: String) -> Double {
        // Используем NaturalLanguage framework для анализа на устройстве
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        
        var totalSentiment = 0.0
        var count = 0
        
        tagger.enumerateTags(in: text.startIndex..<text.endIndex,
                            unit: .paragraph,
                            scheme: .sentimentScore) { sentiment, _ in
            if let sentiment = sentiment {
                totalSentiment += Double(sentiment.rawValue) ?? 0
                count += 1
            }
            return true
        }
        
        return count > 0 ? totalSentiment / Double(count) : 0.0
    }
    
    // MARK: - Извлечение тем и интересов
    private func extractTopics(from texts: [String]) -> [String: Int] {
        let tagger = NLTagger(tagSchemes: [.nameType, .lexicalClass])
        var topicFrequency: [String: Int] = [:]
        
        for text in texts {
            tagger.string = text
            
            // Извлекаем именованные сущности
            tagger.enumerateTags(in: text.startIndex..<text.endIndex,
                                unit: .word,
                                scheme: .nameType) { tag, range in
                if let tag = tag {
                    let entity = String(text[range])
                    topicFrequency[entity, default: 0] += 1
                }
                return true
            }
            
            // Извлекаем существительные как потенциальные темы
            tagger.enumerateTags(in: text.startIndex..<text.endIndex,
                                unit: .word,
                                scheme: .lexicalClass) { tag, range in
                if tag == .noun {
                    let noun = String(text[range]).lowercased()
                    if noun.count > 3 { // Фильтруем короткие слова
                        topicFrequency[noun, default: 0] += 1
                    }
                }
                return true
            }
        }
        
        return topicFrequency
    }
    
    // MARK: - Анализ категорий
    private func analyzeCategoryFrequency(_ interactions: [UserInteraction]) -> [String: Double] {
        var categoryScores: [String: Double] = [:]
        let totalInteractions = Double(interactions.count)
        
        for interaction in interactions {
            if let category = interaction.category {
                categoryScores[category, default: 0] += 1.0
                
                // Увеличиваем вес для важных действий
                switch interaction.type {
                case .addedToCart:
                    categoryScores[category, default: 0] += 2.0
                case .viewedProduct:
                    categoryScores[category, default: 0] += 0.5
                default:
                    break
                }
            }
        }
        
        // Нормализуем scores
        for (category, score) in categoryScores {
            categoryScores[category] = score / totalInteractions
        }
        
        return categoryScores
    }
    
    // MARK: - Расчет тренда настроений
    private func calculateSentimentTrend(_ sentiments: [Double]) -> SentimentTrend {
        guard sentiments.count > 1 else { return .neutral }
        
        let recentSentiments = Array(sentiments.suffix(10))
        let olderSentiments = Array(sentiments.prefix(sentiments.count - 10))
        
        let recentAverage = recentSentiments.reduce(0, +) / Double(recentSentiments.count)
        let olderAverage = olderSentiments.reduce(0, +) / Double(olderSentiments.count)
        
        if recentAverage > 0.2 {
            return .positive
        } else if recentAverage < -0.2 {
            return .negative
        } else if recentAverage > olderAverage + 0.1 {
            return .improving
        } else if recentAverage < olderAverage - 0.1 {
            return .declining
        } else {
            return .neutral
        }
    }
}

// MARK: - Анализатор паттернов поведения
class BehaviorPatternAnalyzer {
    
    func detectPattern(_ interactions: [UserInteraction]) -> EngagementPattern {
        // Анализ времени активности
        let peakHours = analyzePeakHours(interactions)
        
        // Средняя продолжительность сессии
        let avgDuration = calculateAverageSessionDuration(interactions)
        
        // Частота взаимодействий
        let frequency = calculateInteractionFrequency(interactions)
        
        // Предпочитаемый тип контента
        let preferredContent = detectPreferredContentType(interactions)
        
        return EngagementPattern(
            peakHours: peakHours,
            averageSessionDuration: avgDuration,
            interactionFrequency: frequency,
            preferredContentType: preferredContent
        )
    }
    
    private func analyzePeakHours(_ interactions: [UserInteraction]) -> [Int] {
        var hourCounts: [Int: Int] = [:]
        let calendar = Calendar.current
        
        for interaction in interactions {
            let hour = calendar.component(.hour, from: interaction.timestamp)
            hourCounts[hour, default: 0] += 1
        }
        
        // Возвращаем топ-3 часа активности
        return hourCounts.sorted { $0.value > $1.value }
            .prefix(3)
            .map { $0.key }
    }
    
    private func calculateAverageSessionDuration(_ interactions: [UserInteraction]) -> TimeInterval {
        let durations = interactions.compactMap { $0.duration }
        guard !durations.isEmpty else { return 0 }
        return durations.reduce(0, +) / Double(durations.count)
    }
    
    private func calculateInteractionFrequency(_ interactions: [UserInteraction]) -> Double {
        guard interactions.count > 1 else { return 0 }
        
        let sortedInteractions = interactions.sorted { $0.timestamp < $1.timestamp }
        let firstDate = sortedInteractions.first!.timestamp
        let lastDate = sortedInteractions.last!.timestamp
        let daysBetween = lastDate.timeIntervalSince(firstDate) / 86400
        
        return daysBetween > 0 ? Double(interactions.count) / daysBetween : Double(interactions.count)
    }
    
    private func detectPreferredContentType(_ interactions: [UserInteraction]) -> String {
        var typeCounts: [InteractionType: Int] = [:]
        
        for interaction in interactions {
            typeCounts[interaction.type, default: 0] += 1
        }
        
        let mostFrequent = typeCounts.max { $0.value < $1.value }
        
        switch mostFrequent?.key {
        case .readArticle:
            return "articles"
        case .watchedVideo:
            return "videos"
        case .viewedProduct:
            return "products"
        default:
            return "mixed"
        }
    }
}

// MARK: - Пример использования
class UserProfileExample {
    let profiler = PrivacyPreservingProfiler()
    
    func demonstrateProfileAnalysis() {
        // Создаем тестовые взаимодействия пользователя
        let interactions = generateSampleInteractions()
        
        // Анализируем профиль полностью на устройстве
        let profile = profiler.analyzeUserInterests(from: interactions)
        
        // Выводим результаты
        print("=== Анализ профиля пользователя (On-Device) ===")
        print("Интересы: \(profile.interests.joined(separator: ", "))")
        print("Тренд настроений: \(profile.sentimentTrend)")
        print("Часы активности: \(profile.engagementPattern.peakHours)")
        print("Средняя длительность сессии: \(profile.engagementPattern.averageSessionDuration) сек")
        print("Частота взаимодействий: \(profile.engagementPattern.interactionFrequency) в день")
        print("Предпочитаемый контент: \(profile.engagementPattern.preferredContentType)")
        print("Топ категории:")
        for (category, score) in profile.preferredCategories.sorted(by: { $0.value > $1.value }).prefix(3) {
            print("  - \(category): \(String(format: "%.2f", score * 100))%")
        }
        print("Обработка: \(profile.processingLocation)")
        print("Уровень приватности: \(profile.privacyLevel)")
    }
    
    private func generateSampleInteractions() -> [UserInteraction] {
        // Генерируем тестовые данные для демонстрации
        return [
            UserInteraction(
                timestamp: Date().addingTimeInterval(-86400 * 7),
                type: .viewedProduct,
                textContent: "iPhone 16 Pro с улучшенной камерой для профессиональной съемки",
                category: "Смартфоны",
                sentiment: 0.8,
                duration: 120
            ),
            UserInteraction(
                timestamp: Date().addingTimeInterval(-86400 * 6),
                type: .readArticle,
                textContent: "Новые возможности машинного обучения в iOS 18",
                category: "Технологии",
                sentiment: 0.6,
                duration: 300
            ),
            UserInteraction(
                timestamp: Date().addingTimeInterval(-86400 * 5),
                type: .searchQuery,
                textContent: "лучшие приложения для обработки фото",
                category: "Приложения",
                sentiment: 0.0,
                duration: 30
            ),
            UserInteraction(
                timestamp: Date().addingTimeInterval(-86400 * 4),
                type: .watchedVideo,
                textContent: "Обзор новых функций камеры в iPhone",
                category: "Видео",
                sentiment: 0.7,
                duration: 600
            ),
            UserInteraction(
                timestamp: Date().addingTimeInterval(-86400 * 3),
                type: .addedToCart,
                textContent: "Штатив для смартфона с дистанционным управлением",
                category: "Аксессуары",
                sentiment: 0.9,
                duration: 45
            )
        ]
    }
}
