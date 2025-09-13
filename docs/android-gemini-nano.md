# Android Gemini Nano Setup Guide

## Обзор

Gemini Nano — это компактная версия модели Gemini от Google, оптимизированная для работы на Android устройствах. Обеспечивает генерацию текста, суммаризацию и мультимодальные возможности полностью на устройстве.

## Требования

### Минимальные требования
- **Android 14** (API level 34)
- **RAM**: 6GB минимум, 8GB рекомендуется
- **Хранилище**: 2GB свободного места

### Поддерживаемые устройства
- Pixel 8 Pro и новее
- Pixel 9 серия
- Samsung Galaxy S24 серия
- OnePlus 12
- Xiaomi 14 серия

## Установка

### 1. Добавление зависимостей

```kotlin
// app/build.gradle.kts
dependencies {
    // Gemini Nano через ML Kit
    implementation("com.google.mlkit:genai:16.0.0-beta1")
    implementation("com.google.android.gms:play-services-genai:16.0.0-beta1")
    
    // Дополнительные ML Kit API
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("com.google.mlkit:image-labeling:17.0.9")
    implementation("com.google.mlkit:smart-reply:17.0.3")
}
```

### 2. Настройка манифеста

```xml
<!-- AndroidManifest.xml -->
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />

<application>
    <meta-data
        android:name="com.google.mlkit.genai.model_download"
        android:value="on_demand" />
</application>
```

### 3. Проверка доступности

```kotlin
class GeminiChecker(private val context: Context) {
    suspend fun checkAvailability(): ModelStatus {
        val client = Summarization.getClient(
            SummarizerOptions.builder(context).build()
        )
        
        return when (val status = client.checkFeatureStatus().await()) {
            FeatureStatus.AVAILABLE -> ModelStatus.Ready
            FeatureStatus.DOWNLOADABLE -> ModelStatus.NeedsDownload
            FeatureStatus.UNAVAILABLE -> ModelStatus.NotSupported
            else -> ModelStatus.Unknown
        }
    }
}
```

## Основные API

### Суммаризация текста

```kotlin
class TextSummarizer(context: Context) {
    private val client = Summarization.getClient(
        SummarizerOptions.builder(context)
            .setOutputFormat(OutputFormat.BULLET_LIST)
            .setLanguage(Language.RUSSIAN)
            .build()
    )
    
    suspend fun summarize(text: String): String {
        // Проверка и загрузка модели
        if (client.checkFeatureStatus().await() == FeatureStatus.DOWNLOADABLE) {
            client.downloadFeature(
                DownloadConditions.Builder()
                    .requireWifi()
                    .build()
            ).await()
        }
        
        val request = SummarizationRequest.builder(text)
            .setMaxOutputTokens(150)
            .build()
            
        return client.summarize(request).await().summary
    }
}
```

### Генерация текста

```kotlin
class TextGenerator(context: Context) {
    private val client = TextGeneration.getClient(
        TextGenerationOptions.builder(context)
            .setTemperature(0.7f)
            .setTopK(40)
            .setTopP(0.9f)
            .build()
    )
    
    suspend fun generate(
        prompt: String,
        maxTokens: Int = 200
    ): String {
        val request = TextGenerationRequest.builder(prompt)
            .setMaxOutputTokens(maxTokens)
            .setStopSequences(listOf("END", "\n\n"))
            .build()
            
        return client.generate(request).await().generatedText
    }
    
    fun generateStream(
        prompt: String
    ): Flow<String> = flow {
        val request = TextGenerationRequest.builder(prompt)
            .setStreamingEnabled(true)
            .build()
            
        client.generateStream(request).collect { chunk ->
            emit(chunk.text)
        }
    }
}
```

### Анализ изображений

```kotlin
class ImageAnalyzer(context: Context) {
    private val client = ImageDescription.getClient(
        ImageDescriberOptions.builder(context)
            .setDetailLevel(DetailLevel.HIGH)
            .build()
    )
    
    suspend fun describeImage(bitmap: Bitmap): String {
        val request = ImageDescriptionRequest.builder(bitmap)
            .setLanguage("ru")
            .setMaxLength(200)
            .build()
            
        return client.describe(request).await().description
    }
    
    suspend fun analyzeWithQuestion(
        bitmap: Bitmap,
        question: String
    ): String {
        val request = ImageQuestionRequest.builder(bitmap)
            .setQuestion(question)
            .build()
            
        return client.answer(request).await().answer
    }
}
```

## Архитектура интеграции

### ViewModel с Gemini Nano

```kotlin
class GeminiViewModel(
    private val repository: GeminiRepository
) : ViewModel() {
    
    private val _uiState = MutableStateFlow(GeminiUiState())
    val uiState: StateFlow<GeminiUiState> = _uiState.asStateFlow()
    
    fun processText(input: String) {
        viewModelScope.launch {
            _uiState.update { it.copy(isLoading = true) }
            
            try {
                val result = repository.processText(input)
                _uiState.update { 
                    it.copy(
                        isLoading = false,
                        result = result,
                        error = null
                    )
                }
            } catch (e: Exception) {
                _uiState.update {
                    it.copy(
                        isLoading = false,
                        error = e.message
                    )
                }
            }
        }
    }
}

data class GeminiUiState(
    val isLoading: Boolean = false,
    val result: String? = null,
    val error: String? = null,
    val modelStatus: ModelStatus = ModelStatus.Unknown
)
```

### Repository Pattern

```kotlin
class GeminiRepository(
    private val textGenerator: TextGenerator,
    private val summarizer: TextSummarizer,
    private val imageAnalyzer: ImageAnalyzer
) {
    suspend fun processText(
        input: String,
        mode: ProcessingMode
    ): String = withContext(Dispatchers.IO) {
        when (mode) {
            ProcessingMode.GENERATE -> textGenerator.generate(input)
            ProcessingMode.SUMMARIZE -> summarizer.summarize(input)
            ProcessingMode.CLASSIFY -> classifyText(input)
        }
    }
    
    private suspend fun classifyText(text: String): String {
        val prompt = """
            Классифицируй следующий текст по категориям:
            - Технологии
            - Бизнес
            - Развлечения
            - Образование
            - Другое
            
            Текст: $text
            
            Категория:
        """.trimIndent()
        
        return textGenerator.generate(prompt, maxTokens = 20)
    }
}

enum class ProcessingMode {
    GENERATE, SUMMARIZE, CLASSIFY
}
```

## Compose UI интеграция

```kotlin
@Composable
fun GeminiNanoScreen(
    viewModel: GeminiViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        // Статус модели
        ModelStatusCard(status = uiState.modelStatus)
        
        Spacer(modifier = Modifier.height(16.dp))
        
        // Поле ввода
        OutlinedTextField(
            value = inputText,
            onValueChange = { inputText = it },
            label = { Text("Введите текст") },
            modifier = Modifier.fillMaxWidth()
        )
        
        Spacer(modifier = Modifier.height(8.dp))
        
        // Кнопки действий
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceEvenly
        ) {
            Button(
                onClick = { viewModel.generate(inputText) },
                enabled = !uiState.isLoading
            ) {
                Text("Генерировать")
            }
            
            Button(
                onClick = { viewModel.summarize(inputText) },
                enabled = !uiState.isLoading
            ) {
                Text("Суммировать")
            }
        }
        
        // Результат
        if (uiState.isLoading) {
            Box(
                modifier = Modifier.fillMaxWidth(),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator()
            }
        }
        
        uiState.result?.let { result ->
            Card(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 16.dp)
            ) {
                Text(
                    text = result,
                    modifier = Modifier.padding(16.dp)
                )
            }
        }
        
        uiState.error?.let { error ->
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(
                    containerColor = MaterialTheme.colorScheme.errorContainer
                )
            ) {
                Text(
                    text = error,
                    color = MaterialTheme.colorScheme.onErrorContainer,
                    modifier = Modifier.padding(16.dp)
                )
            }
        }
    }
}
```

## Производительность

### Метрики на разных устройствах

| Устройство | Первый токен | Скорость | RAM | Батарея/час |
|------------|--------------|----------|-----|-------------|
| Pixel 8 Pro | 200ms | 48 tok/s | 1.5GB | 4% |
| Pixel 9 Pro | 150ms | 65 tok/s | 1.3GB | 3% |
| Galaxy S24 Ultra | 180ms | 52 tok/s | 1.6GB | 4% |
| OnePlus 12 | 220ms | 42 tok/s | 1.8GB | 5% |

### Оптимизации

```kotlin
class OptimizedGeminiManager {
    // Кэширование результатов
    private val cache = LruCache<String, String>(100)
    
    // Батчинг запросов
    private val requestQueue = mutableListOf<Request>()
    private val batchProcessor = CoroutineScope(Dispatchers.IO)
    
    suspend fun processBatch(requests: List<String>): List<String> {
        return coroutineScope {
            requests.map { request ->
                async {
                    // Проверка кэша
                    cache.get(request) ?: run {
                        val result = processRequest(request)
                        cache.put(request, result)
                        result
                    }
                }
            }.awaitAll()
        }
    }
    
    // Throttling для батареи
    private val rateLimiter = RateLimiter(
        maxRequests = 10,
        windowMs = 1000
    )
    
    suspend fun processWithThrottle(request: String): String {
        rateLimiter.acquire()
        return processRequest(request)
    }
}
```

## Best Practices

### 1. Управление жизненным циклом

```kotlin
class GeminiLifecycleManager(
    private val lifecycle: Lifecycle
) : DefaultLifecycleObserver {
    
    private var geminiClient: GeminiClient? = null
    
    override fun onStart(owner: LifecycleOwner) {
        // Инициализация при старте
        geminiClient = GeminiClient.create()
    }
    
    override fun onStop(owner: LifecycleOwner) {
        // Освобождение ресурсов
        geminiClient?.release()
        geminiClient = null
    }
}
```

### 2. Обработка ошибок

```kotlin
sealed class GeminiError : Exception() {
    object ModelNotAvailable : GeminiError()
    object NetworkRequired : GeminiError()
    object QuotaExceeded : GeminiError()
    data class Unknown(override val message: String) : GeminiError()
}

suspend fun safeGeminiCall(
    block: suspend () -> String
): Result<String> = try {
    Result.success(block())
} catch (e: ModelNotAvailableException) {
    Result.failure(GeminiError.ModelNotAvailable)
} catch (e: NetworkRequiredException) {
    Result.failure(GeminiError.NetworkRequired)
} catch (e: Exception) {
    Result.failure(GeminiError.Unknown(e.message ?: "Unknown error"))
}
```

### 3. Тестирование

```kotlin
@Test
fun testGeminiIntegration() = runTest {
    // Mock Gemini client
    val mockClient = mockk<GeminiClient>()
    coEvery { 
        mockClient.generate(any()) 
    } returns "Mocked response"
    
    val repository = GeminiRepository(mockClient)
    val result = repository.processText("Test input")
    
    assertEquals("Mocked response", result)
    coVerify { mockClient.generate("Test input") }
}
```

## Troubleshooting

### Проблема: Модель недоступна
```kotlin
// Решение: Проверка поддержки устройства
if (Build.VERSION.SDK_INT < 34) {
    // Используйте облачный API как fallback
}
```

### Проблема: Медленная загрузка модели
```kotlin
// Решение: Предзагрузка при старте приложения
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        GlobalScope.launch {
            GeminiPreloader.preloadModels()
        }
    }
}
```

### Проблема: Высокое потребление батареи
```kotlin
// Решение: Используйте батчинг и кэширование
val optimizer = GeminiOptimizer(
    enableBatching = true,
    cacheSize = 100,
    maxRequestsPerMinute = 30
)
```

## Ресурсы

- [Official Documentation](https://ai.google.dev/edge)
- [ML Kit Samples](https://github.com/googlesamples/mlkit)
- [Gemini Nano Codelab](https://codelabs.developers.google.com/gemini-nano)
- [Performance Guidelines](https://developer.android.com/ai/performance)
