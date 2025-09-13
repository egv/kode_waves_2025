import Foundation
import SwiftUI
import CoreML
import NaturalLanguage

// MARK: - Персонализация описаний товаров на устройстве
// Практический кейс #2 из презентации

struct Product {
    let id: String
    let name: String
    let baseDescription: String
    let category: String
    let features: [String]
    let price: Double
    let images: [String]
}

struct UserContext {
    let interests: [String]
    let prefersSimplicity: Bool
    let isTechnical: Bool
    let focusOnValue: Bool
    let purchaseHistory: [String]
    let browsingBehavior: BrowsingPattern
}

struct BrowsingPattern {
    let avgTimeOnProduct: TimeInterval
    let priceRange: ClosedRange<Double>
    let preferredBrands: [String]
}

struct PersonalizedContent {
    let title: String
    let description: String
    let highlights: [String]
    let callToAction: String
    let relevanceScore: Double
}

// MARK: - Генератор персонализированных описаний
@available(iOS 18.0, *)
class PersonalizedDescriptionGenerator {
    private let textGenerator = LocalTextGenerator()
    private let sentimentAnalyzer = NLTagger(tagSchemes: [.sentimentScore])
    
    // MARK: - Главная функция персонализации
    func generateDescription(
        product: Product,
        userContext: UserContext
    ) async -> PersonalizedContent {
        
        // Анализируем соответствие продукта и пользователя
        let relevanceScore = calculateRelevance(product: product, context: userContext)
        
        // Адаптируем заголовок
        let personalizedTitle = await adaptTitle(product.name, context: userContext)
        
        // Генерируем персонализированное описание
        let description = await generateAdaptedDescription(
            product: product,
            context: userContext
        )
        
        // Выбираем релевантные характеристики
        let highlights = selectRelevantHighlights(
            features: product.features,
            context: userContext
        )
        
        // Создаем персонализированный CTA
        let cta = generateCallToAction(
            product: product,
            context: userContext,
            relevance: relevanceScore
        )
        
        return PersonalizedContent(
            title: personalizedTitle,
            description: description,
            highlights: highlights,
            callToAction: cta,
            relevanceScore: relevanceScore
        )
    }
    
    // MARK: - Адаптация заголовка
    private func adaptTitle(_ originalTitle: String, context: UserContext) async -> String {
        if context.prefersSimplicity {
            return simplifyTitle(originalTitle)
        } else if context.isTechnical {
            return enhanceTechnicalTitle(originalTitle)
        } else if context.focusOnValue {
            return addValueProposition(originalTitle)
        }
        
        return originalTitle
    }
    
    // MARK: - Генерация адаптированного описания
    private func generateAdaptedDescription(
        product: Product,
        context: UserContext
    ) async -> String {
        
        let prompt = buildPersonalizationPrompt(product: product, context: context)
        
        // Используем локальную модель для генерации
        let generatedText = await textGenerator.generate(
            prompt: prompt,
            maxLength: 150,
            temperature: 0.7
        )
        
        // Постобработка для соответствия стилю
        return postProcessDescription(generatedText, context: context)
    }
    
    // MARK: - Построение промпта для персонализации
    private func buildPersonalizationPrompt(product: Product, context: UserContext) -> String {
        var prompt = "Опиши товар '\(product.name)' "
        
        if context.prefersSimplicity {
            prompt += "простыми словами, избегая технических терминов. "
        } else if context.isTechnical {
            prompt += "с акцентом на технические характеристики и инновации. "
        }
        
        if context.focusOnValue {
            prompt += "Подчеркни соотношение цены и качества. "
        }
        
        if !context.interests.isEmpty {
            prompt += "Учти интересы пользователя: \(context.interests.joined(separator: ", ")). "
        }
        
        prompt += "Базовое описание: \(product.baseDescription)"
        
        return prompt
    }
    
    // MARK: - Выбор релевантных характеристик
    private func selectRelevantHighlights(
        features: [String],
        context: UserContext
    ) -> [String] {
        
        var scoredFeatures: [(feature: String, score: Double)] = []
        
        for feature in features {
            let score = calculateFeatureRelevance(feature: feature, context: context)
            scoredFeatures.append((feature, score))
        }
        
        // Сортируем по релевантности и берем топ-5
        return scoredFeatures
            .sorted { $0.score > $1.score }
            .prefix(5)
            .map { $0.feature }
    }
    
    // MARK: - Расчет релевантности характеристики
    private func calculateFeatureRelevance(feature: String, context: UserContext) -> Double {
        var score = 0.5 // Базовый score
        
        // Проверяем соответствие интересам
        for interest in context.interests {
            if feature.lowercased().contains(interest.lowercased()) {
                score += 0.3
            }
        }
        
        // Учитываем предпочтения по сложности
        if context.prefersSimplicity {
            // Простые характеристики важнее
            if !containsTechnicalTerms(feature) {
                score += 0.2
            }
        } else if context.isTechnical {
            // Технические характеристики важнее
            if containsTechnicalTerms(feature) {
                score += 0.2
            }
        }
        
        return min(score, 1.0)
    }
    
    // MARK: - Генерация CTA
    private func generateCallToAction(
        product: Product,
        context: UserContext,
        relevance: Double
    ) -> String {
        
        if relevance > 0.8 {
            if context.focusOnValue {
                return "Получите максимум за свои деньги - купите сейчас!"
            } else if context.isTechnical {
                return "Откройте для себя передовые технологии"
            } else {
                return "Идеально подходит для вас - добавьте в корзину"
            }
        } else if relevance > 0.5 {
            return "Узнайте больше о этом товаре"
        } else {
            return "Посмотреть подробности"
        }
    }
    
    // MARK: - Вспомогательные методы
    private func calculateRelevance(product: Product, context: UserContext) -> Double {
        var score = 0.0
        
        // Соответствие категории интересам
        for interest in context.interests {
            if product.category.lowercased().contains(interest.lowercased()) {
                score += 0.3
            }
        }
        
        // Соответствие ценовому диапазону
        if context.browsingBehavior.priceRange.contains(product.price) {
            score += 0.2
        }
        
        // История покупок в той же категории
        if context.purchaseHistory.contains(where: { $0 == product.category }) {
            score += 0.2
        }
        
        // Предпочитаемые бренды
        for brand in context.browsingBehavior.preferredBrands {
            if product.name.contains(brand) {
                score += 0.3
                break
            }
        }
        
        return min(score, 1.0)
    }
    
    private func simplifyTitle(_ title: String) -> String {
        // Убираем технические термины и аббревиатуры
        let simplified = title
            .replacingOccurrences(of: "Pro", with: "Профессиональный")
            .replacingOccurrences(of: "Max", with: "Максимальный")
            .replacingOccurrences(of: "Ultra", with: "Супер")
        
        return simplified
    }
    
    private func enhanceTechnicalTitle(_ title: String) -> String {
        // Добавляем технические детали если их нет
        if !title.contains(where: { $0.isNumber }) {
            return "\(title) - Высокотехнологичное решение"
        }
        return title
    }
    
    private func addValueProposition(_ title: String) -> String {
        return "\(title) - Лучшая цена!"
    }
    
    private func containsTechnicalTerms(_ text: String) -> Bool {
        let technicalTerms = ["RAM", "CPU", "GPU", "MHz", "GHz", "API", "SDK"]
        return technicalTerms.contains { text.contains($0) }
    }
    
    private func postProcessDescription(_ text: String, context: UserContext) -> String {
        var processed = text
        
        // Адаптация длины
        if context.prefersSimplicity {
            // Укорачиваем до 2-3 предложений
            let sentences = processed.components(separatedBy: ". ")
            if sentences.count > 3 {
                processed = sentences.prefix(3).joined(separator: ". ") + "."
            }
        }
        
        return processed
    }
}

// MARK: - Локальный генератор текста
class LocalTextGenerator {
    // Заглушка для локальной генерации текста
    // В реальном приложении здесь будет интеграция с Core ML или Foundation Models
    
    func generate(prompt: String, maxLength: Int, temperature: Float) async -> String {
        // Симуляция генерации
        await Task.sleep(100_000_000) // 100ms
        
        // В реальности здесь будет вызов локальной модели
        return "Этот продукт идеально подходит для ваших потребностей. " +
               "Современные технологии обеспечивают высокую производительность. " +
               "Отличное соотношение цены и качества делает его оптимальным выбором."
    }
}

// MARK: - SwiftUI View для демонстрации
@available(iOS 18.0, *)
struct ProductPersonalizationView: View {
    @State private var selectedProduct: Product?
    @State private var personalizedContent: PersonalizedContent?
    @State private var isGenerating = false
    @State private var userPreferences = UserPreferences()
    
    let generator = PersonalizedDescriptionGenerator()
    
    // Пример товаров
    let products = [
        Product(
            id: "1",
            name: "iPhone 16 Pro Max",
            baseDescription: "Флагманский смартфон с передовыми технологиями",
            category: "Смартфоны",
            features: [
                "A18 Pro чип с Neural Engine",
                "Камера 48MP с AI обработкой",
                "Titanium корпус",
                "5G поддержка",
                "120Hz ProMotion дисплей"
            ],
            price: 129999,
            images: ["iphone16"]
        ),
        Product(
            id: "2",
            name: "MacBook Air M3",
            baseDescription: "Легкий и мощный ноутбук для работы и творчества",
            category: "Ноутбуки",
            features: [
                "Чип M3 с 8-ядерным CPU",
                "До 18 часов работы от батареи",
                "Дисплей Liquid Retina",
                "Вес всего 1.24 кг",
                "Тихая работа без вентилятора"
            ],
            price: 109999,
            images: ["macbook"]
        )
    ]
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Настройки пользователя
                    UserPreferencesSection(preferences: $userPreferences)
                    
                    Divider()
                    
                    // Список товаров
                    Text("Выберите товар для персонализации")
                        .font(.headline)
                    
                    ForEach(products, id: \.id) { product in
                        ProductCard(product: product) {
                            generatePersonalizedDescription(for: product)
                        }
                    }
                    
                    // Персонализированное описание
                    if let content = personalizedContent {
                        PersonalizedContentView(content: content)
                    }
                }
                .padding()
            }
            .navigationTitle("Персонализация товаров")
        }
    }
    
    func generatePersonalizedDescription(for product: Product) {
        isGenerating = true
        selectedProduct = product
        
        Task {
            let context = UserContext(
                interests: userPreferences.interests.components(separatedBy: ", "),
                prefersSimplicity: userPreferences.prefersSimplicity,
                isTechnical: userPreferences.isTechnical,
                focusOnValue: userPreferences.focusOnValue,
                purchaseHistory: ["Смартфоны", "Аксессуары"],
                browsingBehavior: BrowsingPattern(
                    avgTimeOnProduct: 120,
                    priceRange: 50000...150000,
                    preferredBrands: ["Apple", "Samsung"]
                )
            )
            
            let content = await generator.generateDescription(
                product: product,
                userContext: context
            )
            
            await MainActor.run {
                personalizedContent = content
                isGenerating = false
            }
        }
    }
}

// MARK: - Вспомогательные Views
struct UserPreferences {
    var interests: String = "фотография, технологии"
    var prefersSimplicity: Bool = false
    var isTechnical: Bool = true
    var focusOnValue: Bool = false
}

struct UserPreferencesSection: View {
    @Binding var preferences: UserPreferences
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Настройки персонализации")
                .font(.headline)
            
            TextField("Интересы (через запятую)", text: $preferences.interests)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            
            Toggle("Простые описания", isOn: $preferences.prefersSimplicity)
            Toggle("Технические детали", isOn: $preferences.isTechnical)
            Toggle("Фокус на цене", isOn: $preferences.focusOnValue)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(10)
    }
}

struct ProductCard: View {
    let product: Product
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack {
                VStack(alignment: .leading) {
                    Text(product.name)
                        .font(.headline)
                    Text(product.category)
                        .font(.caption)
                        .foregroundColor(.gray)
                    Text("₽\(Int(product.price))")
                        .font(.subheadline)
                        .bold()
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding()
            .background(Color.blue.opacity(0.1))
            .cornerRadius(10)
        }
    }
}

struct PersonalizedContentView: View {
    let content: PersonalizedContent
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Персонализированное описание")
                .font(.headline)
            
            Text(content.title)
                .font(.title2)
                .bold()
            
            Text(content.description)
                .font(.body)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Ключевые характеристики:")
                    .font(.subheadline)
                    .bold()
                
                ForEach(content.highlights, id: \.self) { highlight in
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(highlight)
                            .font(.caption)
                    }
                }
            }
            
            Button(action: {}) {
                Text(content.callToAction)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            
            HStack {
                Text("Релевантность:")
                ProgressView(value: content.relevanceScore)
                Text("\(Int(content.relevanceScore * 100))%")
            }
            .font(.caption)
        }
        .padding()
        .background(Color.green.opacity(0.1))
        .cornerRadius(10)
    }
}
