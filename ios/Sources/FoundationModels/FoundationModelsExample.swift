import Foundation
import FoundationModels

// MARK: - Foundation Models Framework Example (iOS 18+)
// Пример базового использования Foundation Models для генерации текста

@available(iOS 18.0, *)
class AIAssistant {
    private let session = LanguageModelSession()
    
    enum AIError: Error {
        case modelUnavailable
        case generationFailed
    }
    
    // MARK: - Простая генерация текста
    func generateResponse(prompt: String) async throws -> String {
        // Проверяем доступность модели
        let model = SystemLanguageModel.default
        guard model.availability == .available else {
            throw AIError.modelUnavailable
        }
        
        // Генерация с поддержкой streaming
        let stream = try await session.streamResponse(to: prompt)
        var fullResponse = ""
        
        for try await partial in stream {
            fullResponse = partial.content
            // Здесь можно обновлять UI с частичными результатами
            await MainActor.run {
                // updateUI(with: partial.content)
            }
        }
        
        return fullResponse
    }
    
    // MARK: - Генерация с ограничениями
    func generateWithConstraints(
        prompt: String,
        maxTokens: Int = 200,
        temperature: Float = 0.7
    ) async throws -> String {
        let config = GenerationConfig(
            maxTokens: maxTokens,
            temperature: temperature,
            topP: 0.9,
            stopSequences: ["END", "STOP"]
        )
        
        return try await session.generate(
            prompt: prompt,
            config: config
        )
    }
    
    // MARK: - Структурированная генерация с @Generable
    func generateStructured<T: Generable>(
        _ prompt: String,
        type: T.Type
    ) async throws -> T {
        return try await session.respond(
            to: prompt,
            generating: type
        )
    }
}

// MARK: - Структурированные типы данных
@Generable
struct ProductDescription {
    @Guide(description: "Заголовок товара, оптимизированный под предпочтения пользователя")
    let title: String
    
    @Guide(description: "Персонализированное описание на основе интересов пользователя")
    let description: String
    
    @Guide(.count(3...5), description: "Ключевые характеристики, релевантные для пользователя")
    let features: [String]
    
    @Guide(description: "Рекомендуемая цена с учетом сегмента пользователя")
    let suggestedPrice: Double?
}

@Generable
struct UserProfile {
    @Guide(description: "Основные интересы пользователя")
    let interests: [String]
    
    @Guide(description: "Предпочитаемый стиль коммуникации")
    let communicationStyle: CommunicationStyle
    
    @Guide(description: "Уровень технической подготовки")
    let technicalLevel: TechnicalLevel
}

enum CommunicationStyle: String, Generable {
    case formal = "formal"
    case casual = "casual"
    case technical = "technical"
    case simple = "simple"
}

enum TechnicalLevel: String, Generable {
    case beginner = "beginner"
    case intermediate = "intermediate"
    case advanced = "advanced"
}

// MARK: - Пример использования
@available(iOS 18.0, *)
class FoundationModelsExample {
    let assistant = AIAssistant()
    
    func demonstrateBasicGeneration() async {
        do {
            // Простая генерация
            let response = try await assistant.generateResponse(
                prompt: "Объясни что такое On-Device AI простыми словами"
            )
            print("Ответ: \(response)")
            
            // Генерация с ограничениями
            let shortResponse = try await assistant.generateWithConstraints(
                prompt: "Опиши преимущества On-Device AI",
                maxTokens: 50,
                temperature: 0.5
            )
            print("Краткий ответ: \(shortResponse)")
            
        } catch {
            print("Ошибка генерации: \(error)")
        }
    }
    
    func demonstrateStructuredGeneration() async {
        do {
            // Генерация описания товара
            let product = try await assistant.generateStructured(
                """
                Создай персонализированное описание для iPhone 16 Pro
                для пользователя, интересующегося фотографией и видео
                """,
                type: ProductDescription.self
            )
            
            print("Товар: \(product.title)")
            print("Описание: \(product.description)")
            print("Характеристики: \(product.features.joined(separator: ", "))")
            
            // Анализ профиля пользователя
            let profile = try await assistant.generateStructured(
                """
                Проанализируй профиль пользователя на основе его активности:
                - Часто фотографирует
                - Читает технические статьи
                - Использует профессиональные приложения
                """,
                type: UserProfile.self
            )
            
            print("Интересы: \(profile.interests)")
            print("Стиль: \(profile.communicationStyle)")
            print("Уровень: \(profile.technicalLevel)")
            
        } catch {
            print("Ошибка структурированной генерации: \(error)")
        }
    }
}

// MARK: - SwiftUI View для демонстрации
import SwiftUI

@available(iOS 18.0, *)
struct FoundationModelsView: View {
    @State private var prompt = ""
    @State private var response = ""
    @State private var isGenerating = false
    
    let assistant = AIAssistant()
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Foundation Models Demo")
                .font(.largeTitle)
                .bold()
            
            TextField("Введите запрос...", text: $prompt)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding(.horizontal)
            
            Button(action: generate) {
                if isGenerating {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                } else {
                    Text("Генерировать")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isGenerating || prompt.isEmpty)
            
            ScrollView {
                Text(response)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.gray.opacity(0.1))
            .cornerRadius(10)
            .padding(.horizontal)
            
            Spacer()
        }
        .padding()
    }
    
    func generate() {
        isGenerating = true
        Task {
            do {
                response = try await assistant.generateResponse(prompt: prompt)
            } catch {
                response = "Ошибка: \(error.localizedDescription)"
            }
            isGenerating = false
        }
    }
}
