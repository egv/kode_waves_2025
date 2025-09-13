import 'package:flutter/material.dart';
import 'package:cactus/cactus.dart';
import 'dart:io';
import 'dart:async';

/// Cactus AI Service - универсальный on-device AI для Flutter
/// Пример из презентации для работы с LLM на устройстве
class CactusAIService {
  CactusLM? _model;
  CactusVLM? _visionModel;
  bool _isInitialized = false;
  
  // Параметры модели
  final String defaultModelUrl = 
    'https://huggingface.co/Cactus-Compute/Qwen3-600m-Instruct-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf';
  final String visionModelUrl = 
    'https://huggingface.co/Cactus-Compute/SmolVLM2-500m-Instruct-GGUF/resolve/main/SmolVLM2-500M.gguf';
  final String mmprojUrl = 
    'https://huggingface.co/Cactus-Compute/SmolVLM2-500m-Instruct-GGUF/resolve/main/mmproj-SmolVLM2-500M';
  
  /// Инициализация модели
  Future<void> initialize({
    String? customModelUrl,
    int contextSize = 2048,
    bool loadVisionModel = false,
  }) async {
    try {
      print('🚀 Инициализация Cactus AI...');
      
      // Загружаем основную языковую модель
      _model = await CactusLM.download(
        modelUrl: customModelUrl ?? defaultModelUrl,
        contextSize: contextSize,
        nThreads: Platform.numberOfProcessors ~/ 2,
      );
      
      await _model!.init();
      print('✅ Языковая модель загружена');
      
      // Опционально загружаем vision-language модель
      if (loadVisionModel) {
        _visionModel = await CactusVLM.download(
          modelUrl: visionModelUrl,
          mmprojUrl: mmprojUrl,
          contextSize: contextSize,
        );
        
        await _visionModel!.init();
        print('✅ Vision-Language модель загружена');
      }
      
      _isInitialized = true;
    } catch (e) {
      print('❌ Ошибка инициализации: $e');
      throw Exception('Не удалось инициализировать Cactus AI: $e');
    }
  }
  
  /// Генерация текста с local-first подходом
  Future<String> generateText(
    String prompt, {
    bool useLocalFirst = true,
    int maxTokens = 200,
    double temperature = 0.7,
    List<ChatMessage>? history,
  }) async {
    if (!_isInitialized || _model == null) {
      throw Exception('Модель не инициализирована. Вызовите initialize() сначала.');
    }
    
    // Формируем сообщения
    final messages = [
      if (history != null) ...history,
      ChatMessage(role: 'user', content: prompt),
    ];
    
    try {
      // Local-first с возможностью fallback на облако
      final response = await _model!.completion(
        messages,
        maxTokens: maxTokens,
        temperature: temperature,
        topP: 0.9,
        mode: useLocalFirst ? 'localfirst' : 'remote',
      );
      
      return response.content;
    } catch (e) {
      print('⚠️ Ошибка генерации, пробуем fallback...');
      
      // Fallback на удаленный API если локальная генерация не удалась
      if (useLocalFirst) {
        try {
          final response = await _model!.completion(
            messages,
            maxTokens: maxTokens,
            temperature: temperature,
            mode: 'remote',
          );
          return response.content;
        } catch (fallbackError) {
          throw Exception('Генерация не удалась: $fallbackError');
        }
      }
      
      throw Exception('Генерация не удалась: $e');
    }
  }
  
  /// Streaming генерация для real-time UI обновлений
  Stream<String> generateStream(
    String prompt, {
    int maxTokens = 200,
    double temperature = 0.7,
  }) async* {
    if (!_isInitialized || _model == null) {
      throw Exception('Модель не инициализирована');
    }
    
    final messages = [ChatMessage(role: 'user', content: prompt)];
    
    await for (final chunk in _model!.streamCompletion(
      messages,
      maxTokens: maxTokens,
      temperature: temperature,
    )) {
      yield chunk.content;
    }
  }
  
  /// Анализ изображения с помощью Vision-Language модели
  Future<String> analyzeImage(
    String imagePath,
    String question, {
    int maxTokens = 200,
  }) async {
    if (_visionModel == null) {
      throw Exception('Vision модель не загружена. Установите loadVisionModel: true при инициализации.');
    }
    
    final response = await _visionModel!.completion(
      [ChatMessage(role: 'user', content: question)],
      imagePaths: [imagePath],
      maxTokens: maxTokens,
    );
    
    return response.content;
  }
  
  /// Получение embeddings для семантического поиска
  Future<List<double>> getEmbeddings(String text) async {
    if (!_isInitialized || _model == null) {
      throw Exception('Модель не инициализирована');
    }
    
    return await _model!.embeddings(text);
  }
  
  /// Очистка ресурсов
  void dispose() {
    _model?.dispose();
    _visionModel?.dispose();
    _isInitialized = false;
  }
  
  bool get isInitialized => _isInitialized;
}

/// React Native-style hook для использования Cactus AI
class UseCactusAI {
  final CactusAIService _service = CactusAIService();
  final ValueNotifier<bool> isReady = ValueNotifier(false);
  final ValueNotifier<bool> isGenerating = ValueNotifier(false);
  final ValueNotifier<String?> error = ValueNotifier(null);
  
  Future<void> initialize({bool withVision = false}) async {
    try {
      await _service.initialize(loadVisionModel: withVision);
      isReady.value = true;
    } catch (e) {
      error.value = e.toString();
    }
  }
  
  Future<String?> generateResponse(String prompt) async {
    if (!isReady.value) return null;
    
    isGenerating.value = true;
    error.value = null;
    
    try {
      final response = await _service.generateText(prompt);
      return response;
    } catch (e) {
      error.value = e.toString();
      return null;
    } finally {
      isGenerating.value = false;
    }
  }
  
  Stream<String> generateStream(String prompt) {
    if (!isReady.value) {
      return Stream.error('Model not initialized');
    }
    
    return _service.generateStream(prompt);
  }
  
  void dispose() {
    _service.dispose();
    isReady.dispose();
    isGenerating.dispose();
    error.dispose();
  }
}

/// Пример UI для демонстрации Cactus
class CactusAIDemoScreen extends StatefulWidget {
  @override
  _CactusAIDemoScreenState createState() => _CactusAIDemoScreenState();
}

class _CactusAIDemoScreenState extends State<CactusAIDemoScreen> {
  final UseCactusAI _ai = UseCactusAI();
  final TextEditingController _promptController = TextEditingController();
  final List<ChatMessage> _chatHistory = [];
  String _currentResponse = '';
  bool _isStreaming = false;
  
  // Метрики производительности
  int _tokensGenerated = 0;
  int _processingTimeMs = 0;
  
  @override
  void initState() {
    super.initState();
    _initializeAI();
  }
  
  Future<void> _initializeAI() async {
    await _ai.initialize(withVision: false);
    if (mounted) {
      setState(() {});
    }
  }
  
  Future<void> _generateResponse() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) return;
    
    setState(() {
      _chatHistory.add(ChatMessage(role: 'user', content: prompt));
      _currentResponse = '';
      _isStreaming = true;
      _tokensGenerated = 0;
    });
    
    _promptController.clear();
    
    final startTime = DateTime.now();
    
    // Используем streaming для лучшего UX
    await for (final chunk in _ai.generateStream(prompt)) {
      if (mounted) {
        setState(() {
          _currentResponse = chunk;
          _tokensGenerated++;
        });
      }
    }
    
    final endTime = DateTime.now();
    _processingTimeMs = endTime.difference(startTime).inMilliseconds;
    
    setState(() {
      _chatHistory.add(ChatMessage(role: 'assistant', content: _currentResponse));
      _isStreaming = false;
    });
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Cactus AI Demo'),
        backgroundColor: Colors.green[700],
      ),
      body: Column(
        children: [
          // Статус бар
          Container(
            padding: EdgeInsets.all(8),
            color: Colors.grey[200],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatusChip(
                  label: 'Модель',
                  value: _ai.isReady.value ? '✅ Готова' : '⏳ Загрузка...',
                  color: _ai.isReady.value ? Colors.green : Colors.orange,
                ),
                _StatusChip(
                  label: 'Токены/сек',
                  value: _processingTimeMs > 0 
                    ? '${(_tokensGenerated * 1000 / _processingTimeMs).toStringAsFixed(1)}'
                    : '-',
                  color: Colors.blue,
                ),
                _StatusChip(
                  label: 'Память',
                  value: '~800MB',
                  color: Colors.purple,
                ),
              ],
            ),
          ),
          
          // История чата
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: _chatHistory.length + (_isStreaming ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _chatHistory.length && _isStreaming) {
                  return _MessageBubble(
                    message: ChatMessage(role: 'assistant', content: _currentResponse),
                    isStreaming: true,
                  );
                }
                
                return _MessageBubble(
                  message: _chatHistory[index],
                  isStreaming: false,
                );
              },
            ),
          ),
          
          // Поле ввода
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 4,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptController,
                    decoration: InputDecoration(
                      hintText: 'Введите запрос...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => _generateResponse(),
                  ),
                ),
                SizedBox(width: 8),
                FloatingActionButton(
                  onPressed: _ai.isReady.value && !_isStreaming
                    ? _generateResponse
                    : null,
                  child: Icon(_isStreaming ? Icons.stop : Icons.send),
                  backgroundColor: _ai.isReady.value 
                    ? Colors.green[700]
                    : Colors.grey,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  @override
  void dispose() {
    _ai.dispose();
    _promptController.dispose();
    super.dispose();
  }
}

/// Вспомогательные виджеты
class _StatusChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  
  const _StatusChip({
    required this.label,
    required this.value,
    required this.color,
  });
  
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey[600],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isStreaming;
  
  const _MessageBubble({
    required this.message,
    required this.isStreaming,
  });
  
  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: 8),
        padding: EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isUser ? Colors.green[700] : Colors.grey[200],
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.content,
              style: TextStyle(
                color: isUser ? Colors.white : Colors.black87,
              ),
            ),
            if (isStreaming)
              Padding(
                padding: EdgeInsets.only(top: 4),
                child: LinearProgressIndicator(
                  backgroundColor: Colors.grey[400],
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.green[700]!),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Модель сообщения чата
class ChatMessage {
  final String role;
  final String content;
  
  ChatMessage({required this.role, required this.content});
}
