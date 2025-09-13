package com.ondeviceai.shared

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * Kotlin Multiplatform Mobile - общий код для iOS и Android
 * Бизнес-логика для on-device AI
 */

// Общие модели данных
data class AIModel(
    val id: String,
    val name: String,
    val type: ModelType,
    val size: Long,
    val quantization: QuantizationType,
    val performance: ModelPerformance
)

enum class ModelType {
    TEXT_GENERATION,
    IMAGE_CLASSIFICATION,
    OBJECT_DETECTION,
    TEXT_CLASSIFICATION,
    TRANSLATION
}

enum class QuantizationType {
    FLOAT32,
    FLOAT16,
    INT8,
    INT4
}

data class ModelPerformance(
    val tokensPerSecond: Float,
    val memoryUsageMB: Int,
    val batteryImpactPercent: Float,
    val inferenceTimeMs: Long
)

data class InferenceResult(
    val output: String,
    val confidence: Float,
    val processingTimeMs: Long,
    val tokensGenerated: Int = 0
)

// Интерфейс для платформо-специфичной реализации
expect class PlatformAIEngine() {
    suspend fun loadModel(model: AIModel): Boolean
    suspend fun generateText(prompt: String, maxTokens: Int): InferenceResult
    suspend fun classifyImage(imagePath: String): InferenceResult
    suspend fun classifyText(text: String): InferenceResult
    fun getAvailableModels(): List<AIModel>
    fun getSystemCapabilities(): SystemCapabilities
}

data class SystemCapabilities(
    val hasNeuralEngine: Boolean,
    val maxModelSize: Long,
    val supportedQuantizations: List<QuantizationType>,
    val estimatedThroughput: Float
)

// Общий репозиторий для управления AI моделями
class AIModelRepository {
    private val platformEngine = PlatformAIEngine()
    private val _currentModel = MutableStateFlow<AIModel?>(null)
    val currentModel: StateFlow<AIModel?> = _currentModel.asStateFlow()
    
    private val _isModelLoaded = MutableStateFlow(false)
    val isModelLoaded: StateFlow<Boolean> = _isModelLoaded.asStateFlow()
    
    private val _performanceMetrics = MutableStateFlow<ModelPerformance?>(null)
    val performanceMetrics: StateFlow<ModelPerformance?> = _performanceMetrics.asStateFlow()
    
    suspend fun loadModel(modelId: String): Boolean {
        val model = getAvailableModels().find { it.id == modelId } ?: return false
        
        val success = platformEngine.loadModel(model)
        if (success) {
            _currentModel.value = model
            _isModelLoaded.value = true
        }
        
        return success
    }
    
    suspend fun generateText(
        prompt: String, 
        maxTokens: Int = 200
    ): InferenceResult {
        if (!_isModelLoaded.value) {
            throw IllegalStateException("Модель не загружена")
        }
        
        val result = platformEngine.generateText(prompt, maxTokens)
        updatePerformanceMetrics(result)
        return result
    }
    
    suspend fun classifyImage(imagePath: String): InferenceResult {
        if (!_isModelLoaded.value) {
            throw IllegalStateException("Модель не загружена")
        }
        
        return platformEngine.classifyImage(imagePath)
    }
    
    suspend fun classifyText(text: String): InferenceResult {
        if (!_isModelLoaded.value) {
            throw IllegalStateException("Модель не загружена")
        }
        
        return platformEngine.classifyText(text)
    }
    
    fun getAvailableModels(): List<AIModel> {
        return platformEngine.getAvailableModels()
    }
    
    fun getSystemCapabilities(): SystemCapabilities {
        return platformEngine.getSystemCapabilities()
    }
    
    private fun updatePerformanceMetrics(result: InferenceResult) {
        val tokensPerSecond = if (result.tokensGenerated > 0 && result.processingTimeMs > 0) {
            (result.tokensGenerated * 1000f) / result.processingTimeMs
        } else {
            0f
        }
        
        _performanceMetrics.value = ModelPerformance(
            tokensPerSecond = tokensPerSecond,
            memoryUsageMB = estimateMemoryUsage(),
            batteryImpactPercent = estimateBatteryImpact(result.processingTimeMs),
            inferenceTimeMs = result.processingTimeMs
        )
    }
    
    private fun estimateMemoryUsage(): Int {
        // Оценка использования памяти на основе размера модели
        return when (_currentModel.value?.quantization) {
            QuantizationType.INT4 -> 400
            QuantizationType.INT8 -> 600
            QuantizationType.FLOAT16 -> 900
            QuantizationType.FLOAT32 -> 1500
            null -> 0
        }
    }
    
    private fun estimateBatteryImpact(processingTimeMs: Long): Float {
        // Примерная оценка влияния на батарею
        return when {
            processingTimeMs < 50 -> 1f
            processingTimeMs < 200 -> 3f
            processingTimeMs < 500 -> 5f
            else -> 8f
        }
    }
}

// Use Cases для бизнес-логики
class UserProfileAnalyzer(
    private val repository: AIModelRepository
) {
    suspend fun analyzeUserBehavior(
        interactions: List<UserInteraction>
    ): UserProfile {
        // Подготовка данных для анализа
        val textData = interactions
            .mapNotNull { it.textContent }
            .joinToString("\n")
        
        val prompt = buildAnalysisPrompt(textData)
        
        // Анализ с помощью on-device модели
        val result = repository.generateText(prompt, maxTokens = 300)
        
        // Парсинг результата в структурированный профиль
        return parseProfileFromResult(result.output)
    }
    
    private fun buildAnalysisPrompt(textData: String): String {
        return """
            Analyze the following user interactions and extract:
            1. Main interests (top 5)
            2. Sentiment trend
            3. Engagement level
            4. Preferred content type
            
            Data: $textData
            
            Format the response as JSON.
        """.trimIndent()
    }
    
    private fun parseProfileFromResult(output: String): UserProfile {
        // Простой парсинг - в реальности использовать JSON парсер
        return UserProfile(
            interests = extractInterests(output),
            sentimentScore = extractSentiment(output),
            engagementLevel = EngagementLevel.HIGH,
            preferredCategories = extractCategories(output)
        )
    }
    
    private fun extractInterests(text: String): List<String> {
        // Извлечение интересов из текста
        return listOf("технологии", "мобильная разработка", "AI")
    }
    
    private fun extractSentiment(text: String): Float {
        // Извлечение sentiment score
        return 0.75f
    }
    
    private fun extractCategories(text: String): Map<String, Float> {
        return mapOf(
            "Технологии" to 0.8f,
            "Образование" to 0.6f,
            "Развлечения" to 0.3f
        )
    }
}

data class UserInteraction(
    val timestamp: Long,
    val type: InteractionType,
    val textContent: String?,
    val duration: Long?
)

enum class InteractionType {
    VIEW, CLICK, SCROLL, SHARE, LIKE, COMMENT
}

data class UserProfile(
    val interests: List<String>,
    val sentimentScore: Float,
    val engagementLevel: EngagementLevel,
    val preferredCategories: Map<String, Float>
)

enum class EngagementLevel {
    LOW, MEDIUM, HIGH
}

// Персонализация контента
class ContentPersonalizer(
    private val repository: AIModelRepository
) {
    suspend fun personalizeProduct(
        product: Product,
        userProfile: UserProfile
    ): PersonalizedProduct {
        val prompt = buildPersonalizationPrompt(product, userProfile)
        val result = repository.generateText(prompt, maxTokens = 250)
        
        return PersonalizedProduct(
            originalProduct = product,
            personalizedTitle = extractTitle(result.output),
            personalizedDescription = extractDescription(result.output),
            relevanceScore = calculateRelevance(product, userProfile),
            generatedAt = System.currentTimeMillis()
        )
    }
    
    private fun buildPersonalizationPrompt(
        product: Product,
        profile: UserProfile
    ): String {
        return """
            Personalize this product for a user with interests in: ${profile.interests.joinToString(", ")}
            
            Product: ${product.name}
            Original description: ${product.description}
            
            Create a personalized title and description that emphasizes aspects relevant to the user's interests.
        """.trimIndent()
    }
    
    private fun calculateRelevance(
        product: Product,
        profile: UserProfile
    ): Float {
        var score = 0f
        
        // Проверка соответствия категории
        profile.preferredCategories[product.category]?.let {
            score += it * 0.5f
        }
        
        // Проверка соответствия интересам
        profile.interests.forEach { interest ->
            if (product.name.contains(interest, ignoreCase = true) ||
                product.description.contains(interest, ignoreCase = true)) {
                score += 0.2f
            }
        }
        
        return minOf(score, 1f)
    }
    
    private fun extractTitle(text: String): String {
        // Извлечение заголовка из сгенерированного текста
        return text.lines().firstOrNull() ?: "Персонализированный товар"
    }
    
    private fun extractDescription(text: String): String {
        // Извлечение описания
        return text.lines().drop(1).joinToString("\n")
    }
}

data class Product(
    val id: String,
    val name: String,
    val description: String,
    val category: String,
    val price: Double,
    val imageUrl: String?
)

data class PersonalizedProduct(
    val originalProduct: Product,
    val personalizedTitle: String,
    val personalizedDescription: String,
    val relevanceScore: Float,
    val generatedAt: Long
)

// Менеджер для управления всеми AI функциями
class OnDeviceAIManager {
    private val repository = AIModelRepository()
    val userProfileAnalyzer = UserProfileAnalyzer(repository)
    val contentPersonalizer = ContentPersonalizer(repository)
    
    val currentModel: StateFlow<AIModel?> = repository.currentModel
    val isReady: StateFlow<Boolean> = repository.isModelLoaded
    val performance: StateFlow<ModelPerformance?> = repository.performanceMetrics
    
    suspend fun initialize(modelId: String = "default"): Boolean {
        return repository.loadModel(modelId)
    }
    
    fun getCapabilities(): SystemCapabilities {
        return repository.getSystemCapabilities()
    }
    
    fun getAvailableModels(): List<AIModel> {
        return repository.getAvailableModels()
    }
    
    suspend fun processText(text: String): InferenceResult {
        return repository.classifyText(text)
    }
    
    suspend fun processImage(imagePath: String): InferenceResult {
        return repository.classifyImage(imagePath)
    }
    
    suspend fun generateText(prompt: String, maxTokens: Int = 200): InferenceResult {
        return repository.generateText(prompt, maxTokens)
    }
}
