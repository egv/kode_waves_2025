package com.ondeviceai.examples

import android.content.Context
import android.graphics.Bitmap
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.nl.genaiclient.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext

/**
 * Gemini Nano Manager - управление on-device AI на Android
 * Пример из презентации для работы с ML Kit GenAI APIs
 */
class GeminiNanoManager(private val context: Context) {
    
    // Клиенты для различных задач
    private val summarizer by lazy {
        Summarization.getClient(
            SummarizerOptions.builder(context)
                .setOutputFormat(SummarizerOptions.OutputFormat.BULLET_LIST)
                .setLanguage(SummarizerOptions.Language.ENGLISH)
                .build()
        )
    }
    
    private val imageDescriber by lazy {
        ImageDescription.getClient(
            ImageDescriberOptions.builder(context)
                .setDetailLevel(ImageDescriberOptions.DetailLevel.HIGH)
                .build()
        )
    }
    
    private val textGenerator by lazy {
        TextGeneration.getClient(
            TextGenerationOptions.builder(context)
                .setTemperature(0.7f)
                .setMaxTokens(200)
                .build()
        )
    }
    
    // MARK: - Проверка и загрузка модели
    suspend fun checkAndDownloadModel(): Boolean = withContext(Dispatchers.IO) {
        try {
            val status = summarizer.checkFeatureStatus().await()
            
            when (status) {
                FeatureStatus.AVAILABLE -> {
                    println("Модель доступна и готова к использованию")
                    return@withContext true
                }
                FeatureStatus.DOWNLOADABLE -> {
                    println("Модель доступна для загрузки, начинаем загрузку...")
                    val conditions = DownloadConditions.Builder()
                        .requireWifi()
                        .build()
                    summarizer.downloadFeature(conditions).await()
                    println("Модель успешно загружена")
                    return@withContext true
                }
                FeatureStatus.UNAVAILABLE -> {
                    println("Модель недоступна на этом устройстве")
                    return@withContext false
                }
                else -> {
                    println("Неизвестный статус модели")
                    return@withContext false
                }
            }
        } catch (e: Exception) {
            println("Ошибка при проверке модели: ${e.message}")
            return@withContext false
        }
    }
    
    // MARK: - Суммаризация текста
    suspend fun summarizeContent(
        text: String,
        format: SummarizerOptions.OutputFormat = SummarizerOptions.OutputFormat.BULLET_LIST
    ): String = withContext(Dispatchers.IO) {
        try {
            // Проверяем и загружаем модель при необходимости
            if (!checkAndDownloadModel()) {
                return@withContext "Модель недоступна"
            }
            
            val request = SummarizationRequest.builder(text)
                .setMaxOutputTokens(150)
                .build()
                
            val result = summarizer.summarize(request).await()
            return@withContext result.summary
        } catch (e: Exception) {
            return@withContext "Ошибка суммаризации: ${e.message}"
        }
    }
    
    // MARK: - Описание изображений (мультимодальность)
    suspend fun describeImage(
        bitmap: Bitmap,
        detailLevel: ImageDescriberOptions.DetailLevel = ImageDescriberOptions.DetailLevel.HIGH
    ): String = withContext(Dispatchers.IO) {
        try {
            val request = ImageDescriptionRequest.builder(bitmap)
                .setLanguage("ru") // Русский язык для описания
                .build()
                
            val result = imageDescriber.describe(request).await()
            return@withContext result.description
        } catch (e: Exception) {
            return@withContext "Ошибка описания изображения: ${e.message}"
        }
    }
    
    // MARK: - Генерация текста
    suspend fun generateText(
        prompt: String,
        temperature: Float = 0.7f,
        maxTokens: Int = 200
    ): String = withContext(Dispatchers.IO) {
        try {
            val request = TextGenerationRequest.builder(prompt)
                .setTemperature(temperature)
                .setMaxOutputTokens(maxTokens)
                .setTopP(0.9f)
                .build()
                
            val result = textGenerator.generate(request).await()
            return@withContext result.generatedText
        } catch (e: Exception) {
            return@withContext "Ошибка генерации: ${e.message}"
        }
    }
    
    // MARK: - Классификация текста
    suspend fun classifyText(text: String): List<Classification> = withContext(Dispatchers.IO) {
        try {
            val classifier = TextClassification.getClient(
                TextClassificationOptions.builder(context)
                    .setConfidenceThreshold(0.5f)
                    .build()
            )
            
            val request = TextClassificationRequest.builder(text)
                .setLanguageHints(listOf("ru", "en"))
                .build()
                
            val result = classifier.classify(request).await()
            return@withContext result.classifications
        } catch (e: Exception) {
            println("Ошибка классификации: ${e.message}")
            return@withContext emptyList()
        }
    }
    
    // MARK: - Извлечение сущностей
    suspend fun extractEntities(text: String): List<Entity> = withContext(Dispatchers.IO) {
        try {
            val extractor = EntityExtraction.getClient(
                EntityExtractionOptions.builder(context).build()
            )
            
            val request = EntityExtractionRequest.builder(text).build()
            val result = extractor.extract(request).await()
            
            return@withContext result.entities
        } catch (e: Exception) {
            println("Ошибка извлечения сущностей: ${e.message}")
            return@withContext emptyList()
        }
    }
    
    // MARK: - Пакетная обработка
    suspend fun batchProcess(texts: List<String>): BatchProcessingResult {
        val summaries = mutableListOf<String>()
        val classifications = mutableListOf<List<Classification>>()
        val entities = mutableListOf<List<Entity>>()
        
        for (text in texts) {
            // Параллельная обработка для ускорения
            withContext(Dispatchers.IO) {
                launch { summaries.add(summarizeContent(text)) }
                launch { classifications.add(classifyText(text)) }
                launch { entities.add(extractEntities(text)) }
            }
        }
        
        return BatchProcessingResult(summaries, classifications, entities)
    }
}

// MARK: - Модели данных
data class Classification(
    val categoryName: String,
    val confidence: Float
)

data class Entity(
    val text: String,
    val type: EntityType,
    val confidence: Float
)

enum class EntityType {
    PERSON,
    LOCATION,
    ORGANIZATION,
    DATE,
    PRODUCT,
    OTHER
}

data class BatchProcessingResult(
    val summaries: List<String>,
    val classifications: List<List<Classification>>,
    val entities: List<List<Entity>>
)

// MARK: - Пример использования в Activity
class GeminiNanoExampleActivity : AppCompatActivity() {
    
    private lateinit var geminiManager: GeminiNanoManager
    private lateinit var binding: ActivityGeminiNanoBinding
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityGeminiNanoBinding.inflate(layoutInflater)
        setContentView(binding.root)
        
        geminiManager = GeminiNanoManager(this)
        
        setupUI()
        checkModelAvailability()
    }
    
    private fun setupUI() {
        binding.apply {
            // Кнопка суммаризации
            btnSummarize.setOnClickListener {
                val text = etInput.text.toString()
                if (text.isNotEmpty()) {
                    summarizeText(text)
                }
            }
            
            // Кнопка генерации
            btnGenerate.setOnClickListener {
                val prompt = etInput.text.toString()
                if (prompt.isNotEmpty()) {
                    generateText(prompt)
                }
            }
            
            // Кнопка классификации
            btnClassify.setOnClickListener {
                val text = etInput.text.toString()
                if (text.isNotEmpty()) {
                    classifyText(text)
                }
            }
            
            // Кнопка описания изображения
            btnDescribeImage.setOnClickListener {
                // Запускаем выбор изображения
                pickImage()
            }
        }
    }
    
    private fun checkModelAvailability() {
        lifecycleScope.launch {
            val isAvailable = geminiManager.checkAndDownloadModel()
            if (isAvailable) {
                showToast("Gemini Nano готов к работе!")
                binding.statusText.text = "✅ Модель загружена"
            } else {
                showToast("Gemini Nano недоступен на этом устройстве")
                binding.statusText.text = "❌ Модель недоступна"
            }
        }
    }
    
    private fun summarizeText(text: String) {
        lifecycleScope.launch {
            binding.progressBar.visibility = View.VISIBLE
            
            val startTime = System.currentTimeMillis()
            val summary = geminiManager.summarizeContent(text)
            val processingTime = System.currentTimeMillis() - startTime
            
            binding.apply {
                tvResult.text = "📝 Суммаризация:\n$summary"
                tvPerformance.text = "⚡ Время обработки: ${processingTime}ms"
                progressBar.visibility = View.GONE
            }
        }
    }
    
    private fun generateText(prompt: String) {
        lifecycleScope.launch {
            binding.progressBar.visibility = View.VISIBLE
            
            val startTime = System.currentTimeMillis()
            val generated = geminiManager.generateText(prompt)
            val processingTime = System.currentTimeMillis() - startTime
            
            binding.apply {
                tvResult.text = "✨ Сгенерированный текст:\n$generated"
                tvPerformance.text = "⚡ Время генерации: ${processingTime}ms"
                progressBar.visibility = View.GONE
            }
        }
    }
    
    private fun classifyText(text: String) {
        lifecycleScope.launch {
            binding.progressBar.visibility = View.VISIBLE
            
            val classifications = geminiManager.classifyText(text)
            
            val result = classifications.joinToString("\n") { 
                "${it.categoryName}: ${(it.confidence * 100).toInt()}%"
            }
            
            binding.apply {
                tvResult.text = "🏷️ Классификация:\n$result"
                progressBar.visibility = View.GONE
            }
        }
    }
    
    private fun pickImage() {
        // Код для выбора изображения из галереи
        val intent = Intent(Intent.ACTION_PICK).apply {
            type = "image/*"
        }
        startActivityForResult(intent, REQUEST_IMAGE_PICK)
    }
    
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        
        if (requestCode == REQUEST_IMAGE_PICK && resultCode == RESULT_OK) {
            data?.data?.let { uri ->
                val bitmap = MediaStore.Images.Media.getBitmap(contentResolver, uri)
                describeImage(bitmap)
            }
        }
    }
    
    private fun describeImage(bitmap: Bitmap) {
        lifecycleScope.launch {
            binding.progressBar.visibility = View.VISIBLE
            
            val description = geminiManager.describeImage(bitmap)
            
            binding.apply {
                tvResult.text = "🖼️ Описание изображения:\n$description"
                progressBar.visibility = View.GONE
            }
        }
    }
    
    private fun showToast(message: String) {
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }
    
    companion object {
        private const val REQUEST_IMAGE_PICK = 1001
    }
}
