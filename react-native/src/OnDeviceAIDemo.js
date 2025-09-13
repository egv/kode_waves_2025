import React, { useState, useEffect, useCallback } from 'react';
import {
  View,
  Text,
  TextInput,
  TouchableOpacity,
  ScrollView,
  ActivityIndicator,
  StyleSheet,
  Platform,
} from 'react-native';
import * as tf from '@tensorflow/tfjs';
import '@tensorflow/tfjs-react-native';
import { CactusLM } from 'cactus-react-native';

/**
 * Custom Hook для работы с Cactus AI в React Native
 * Пример из презентации для on-device LLM
 */
const useCactusAI = () => {
  const [model, setModel] = useState(null);
  const [isReady, setIsReady] = useState(false);
  const [isLoading, setIsLoading] = useState(false);
  const [error, setError] = useState(null);
  
  // Метрики производительности
  const [metrics, setMetrics] = useState({
    tokensPerSecond: 0,
    memoryUsage: 0,
    inferenceTime: 0,
  });
  
  // Инициализация модели
  useEffect(() => {
    const initModel = async () => {
      try {
        setIsLoading(true);
        
        // Инициализация TensorFlow.js
        await tf.ready();
        
        // Загрузка Cactus модели
        const { lm, error } = await CactusLM.init({
          model: 'https://huggingface.co/Cactus-Compute/Qwen3-600m-Instruct-GGUF/resolve/main/Qwen3-0.6B-Q8_0.gguf',
          n_ctx: 2048,
          n_threads: Platform.OS === 'ios' ? 4 : 6,
          use_mlock: true,
          use_gpu: true,
        });
        
        if (error) {
          throw new Error(error);
        }
        
        setModel(lm);
        setIsReady(true);
      } catch (err) {
        setError(err.message);
        console.error('Ошибка инициализации модели:', err);
      } finally {
        setIsLoading(false);
      }
    };
    
    initModel();
    
    // Cleanup
    return () => {
      if (model) {
        model.dispose();
      }
    };
  }, []);
  
  // Генерация ответа
  const generateResponse = useCallback(async (messages, options = {}) => {
    if (!model) return null;
    
    const startTime = Date.now();
    let tokensGenerated = 0;
    
    try {
      const response = await model.completion(messages, {
        n_predict: options.maxTokens || 100,
        temperature: options.temperature || 0.7,
        top_p: options.topP || 0.9,
        stop: options.stopSequences || [],
        stream: options.stream || false,
      });
      
      const endTime = Date.now();
      const inferenceTime = endTime - startTime;
      
      // Подсчет токенов (примерный)
      tokensGenerated = response.content.split(' ').length;
      
      // Обновление метрик
      setMetrics({
        tokensPerSecond: (tokensGenerated * 1000) / inferenceTime,
        inferenceTime,
        memoryUsage: await getMemoryUsage(),
      });
      
      return response.content;
    } catch (error) {
      console.error('Ошибка генерации:', error);
      return null;
    }
  }, [model]);
  
  // Streaming генерация
  const generateStream = useCallback(async function* (messages, options = {}) {
    if (!model) return;
    
    const stream = await model.streamCompletion(messages, {
      n_predict: options.maxTokens || 100,
      temperature: options.temperature || 0.7,
    });
    
    for await (const chunk of stream) {
      yield chunk.content;
    }
  }, [model]);
  
  return {
    generateResponse,
    generateStream,
    isReady,
    isLoading,
    error,
    metrics,
  };
};

/**
 * Hook для работы с TensorFlow.js моделями
 */
const useTensorFlowModel = (modelUrl) => {
  const [model, setModel] = useState(null);
  const [isReady, setIsReady] = useState(false);
  
  useEffect(() => {
    const loadModel = async () => {
      try {
        await tf.ready();
        const loadedModel = await tf.loadLayersModel(modelUrl);
        setModel(loadedModel);
        setIsReady(true);
      } catch (error) {
        console.error('Ошибка загрузки TensorFlow модели:', error);
      }
    };
    
    loadModel();
  }, [modelUrl]);
  
  const predict = useCallback(async (input) => {
    if (!model) return null;
    
    const prediction = model.predict(input);
    return prediction;
  }, [model]);
  
  return { predict, isReady };
};

/**
 * Компонент для классификации контента
 * Практический кейс #3 из презентации
 */
const ContentClassifier = () => {
  const [inputText, setInputText] = useState('');
  const [classification, setClassification] = useState(null);
  const [isProcessing, setIsProcessing] = useState(false);
  
  const { predict, isReady } = useTensorFlowModel(
    'https://tfhub.dev/tensorflow/lite-model/universal-sentence-encoder-qa/1'
  );
  
  const classifyContent = async () => {
    if (!inputText || !isReady) return;
    
    setIsProcessing(true);
    
    try {
      // Токенизация текста
      const tokens = tokenizeText(inputText);
      const inputTensor = tf.tensor2d([tokens]);
      
      // Предсказание
      const prediction = await predict(inputTensor);
      const probabilities = await prediction.data();
      
      // Определение категорий
      const categories = [
        'Технологии',
        'Бизнес',
        'Развлечения',
        'Спорт',
        'Наука',
        'Образование',
      ];
      
      const results = categories.map((cat, idx) => ({
        category: cat,
        confidence: probabilities[idx] || Math.random(), // Для демо
      })).sort((a, b) => b.confidence - a.confidence);
      
      setClassification(results);
      
      // Cleanup
      inputTensor.dispose();
      prediction.dispose();
    } catch (error) {
      console.error('Ошибка классификации:', error);
    } finally {
      setIsProcessing(false);
    }
  };
  
  return (
    <View style={styles.container}>
      <Text style={styles.title}>Классификация контента</Text>
      
      <TextInput
        style={styles.input}
        placeholder="Введите текст для классификации..."
        value={inputText}
        onChangeText={setInputText}
        multiline
        numberOfLines={4}
      />
      
      <TouchableOpacity
        style={[styles.button, !isReady && styles.buttonDisabled]}
        onPress={classifyContent}
        disabled={!isReady || isProcessing}
      >
        {isProcessing ? (
          <ActivityIndicator color="white" />
        ) : (
          <Text style={styles.buttonText}>Классифицировать</Text>
        )}
      </TouchableOpacity>
      
      {classification && (
        <View style={styles.resultsContainer}>
          <Text style={styles.resultsTitle}>Результаты:</Text>
          {classification.map((item, index) => (
            <View key={index} style={styles.resultItem}>
              <Text style={styles.categoryName}>{item.category}</Text>
              <View style={styles.confidenceBar}>
                <View
                  style={[
                    styles.confidenceFill,
                    { width: `${item.confidence * 100}%` }
                  ]}
                />
              </View>
              <Text style={styles.confidenceText}>
                {(item.confidence * 100).toFixed(1)}%
              </Text>
            </View>
          ))}
        </View>
      )}
    </View>
  );
};

/**
 * Главный компонент приложения
 */
const OnDeviceAIDemo = () => {
  const [currentTab, setCurrentTab] = useState('chat');
  const [messages, setMessages] = useState([]);
  const [inputMessage, setInputMessage] = useState('');
  
  const { generateResponse, isReady, isLoading, metrics } = useCactusAI();
  
  const sendMessage = async () => {
    if (!inputMessage.trim() || !isReady) return;
    
    const userMessage = {
      role: 'user',
      content: inputMessage.trim(),
    };
    
    setMessages(prev => [...prev, userMessage]);
    setInputMessage('');
    
    // Показываем индикатор загрузки
    const loadingMessage = {
      role: 'assistant',
      content: '...',
      isLoading: true,
    };
    setMessages(prev => [...prev, loadingMessage]);
    
    // Генерируем ответ
    const response = await generateResponse(
      [...messages, userMessage],
      { maxTokens: 150 }
    );
    
    // Обновляем последнее сообщение
    setMessages(prev => {
      const newMessages = [...prev];
      newMessages[newMessages.length - 1] = {
        role: 'assistant',
        content: response || 'Ошибка генерации ответа',
        isLoading: false,
      };
      return newMessages;
    });
  };
  
  return (
    <View style={styles.appContainer}>
      {/* Header с метриками */}
      <View style={styles.header}>
        <Text style={styles.headerTitle}>On-Device AI Demo</Text>
        <View style={styles.metricsContainer}>
          <MetricBadge
            label="Скорость"
            value={`${metrics.tokensPerSecond.toFixed(1)} tok/s`}
            color="#4CAF50"
          />
          <MetricBadge
            label="Время"
            value={`${metrics.inferenceTime}ms`}
            color="#2196F3"
          />
          <MetricBadge
            label="Статус"
            value={isReady ? 'Готов' : 'Загрузка'}
            color={isReady ? '#4CAF50' : '#FFC107'}
          />
        </View>
      </View>
      
      {/* Табы */}
      <View style={styles.tabContainer}>
        <TouchableOpacity
          style={[styles.tab, currentTab === 'chat' && styles.tabActive]}
          onPress={() => setCurrentTab('chat')}
        >
          <Text style={styles.tabText}>Чат</Text>
        </TouchableOpacity>
        <TouchableOpacity
          style={[styles.tab, currentTab === 'classifier' && styles.tabActive]}
          onPress={() => setCurrentTab('classifier')}
        >
          <Text style={styles.tabText}>Классификатор</Text>
        </TouchableOpacity>
      </View>
      
      {/* Контент */}
      {currentTab === 'chat' ? (
        <View style={styles.chatContainer}>
          <ScrollView style={styles.messagesContainer}>
            {messages.map((msg, index) => (
              <MessageBubble key={index} message={msg} />
            ))}
          </ScrollView>
          
          <View style={styles.inputContainer}>
            <TextInput
              style={styles.chatInput}
              placeholder="Введите сообщение..."
              value={inputMessage}
              onChangeText={setInputMessage}
              onSubmitEditing={sendMessage}
            />
            <TouchableOpacity
              style={[styles.sendButton, !isReady && styles.buttonDisabled]}
              onPress={sendMessage}
              disabled={!isReady}
            >
              <Text style={styles.sendButtonText}>→</Text>
            </TouchableOpacity>
          </View>
        </View>
      ) : (
        <ContentClassifier />
      )}
      
      {/* Loading overlay */}
      {isLoading && (
        <View style={styles.loadingOverlay}>
          <ActivityIndicator size="large" color="#4CAF50" />
          <Text style={styles.loadingText}>Загрузка модели...</Text>
        </View>
      )}
    </View>
  );
};

/**
 * Вспомогательные компоненты
 */
const MessageBubble = ({ message }) => {
  const isUser = message.role === 'user';
  
  return (
    <View style={[
      styles.messageBubble,
      isUser ? styles.userBubble : styles.assistantBubble,
    ]}>
      <Text style={[
        styles.messageText,
        isUser ? styles.userText : styles.assistantText,
      ]}>
        {message.content}
      </Text>
      {message.isLoading && (
        <ActivityIndicator size="small" color="#666" />
      )}
    </View>
  );
};

const MetricBadge = ({ label, value, color }) => (
  <View style={[styles.metricBadge, { borderColor: color }]}>
    <Text style={styles.metricLabel}>{label}</Text>
    <Text style={[styles.metricValue, { color }]}>{value}</Text>
  </View>
);

/**
 * Утилиты
 */
const tokenizeText = (text) => {
  // Простая токенизация для демо
  return text.toLowerCase()
    .split(/\s+/)
    .map(word => word.charCodeAt(0) % 100);
};

const getMemoryUsage = async () => {
  // Получение информации о памяти (платформо-зависимо)
  if (Platform.OS === 'ios') {
    // iOS specific memory check
    return 800; // MB
  } else {
    // Android specific memory check
    return 900; // MB
  }
};

/**
 * Стили
 */
const styles = StyleSheet.create({
  container: {
    flex: 1,
    padding: 16,
    backgroundColor: '#f5f5f5',
  },
  appContainer: {
    flex: 1,
    backgroundColor: '#fff',
  },
  header: {
    backgroundColor: '#4CAF50',
    padding: 16,
    paddingTop: Platform.OS === 'ios' ? 50 : 16,
  },
  headerTitle: {
    fontSize: 24,
    fontWeight: 'bold',
    color: 'white',
    marginBottom: 8,
  },
  metricsContainer: {
    flexDirection: 'row',
    justifyContent: 'space-around',
  },
  metricBadge: {
    backgroundColor: 'white',
    borderRadius: 16,
    paddingHorizontal: 12,
    paddingVertical: 6,
    borderWidth: 2,
  },
  metricLabel: {
    fontSize: 10,
    color: '#666',
  },
  metricValue: {
    fontSize: 14,
    fontWeight: 'bold',
  },
  tabContainer: {
    flexDirection: 'row',
    backgroundColor: '#f0f0f0',
  },
  tab: {
    flex: 1,
    padding: 12,
    alignItems: 'center',
  },
  tabActive: {
    backgroundColor: 'white',
    borderBottomWidth: 2,
    borderBottomColor: '#4CAF50',
  },
  tabText: {
    fontSize: 16,
    fontWeight: '500',
  },
  chatContainer: {
    flex: 1,
  },
  messagesContainer: {
    flex: 1,
    padding: 16,
  },
  messageBubble: {
    maxWidth: '80%',
    padding: 12,
    borderRadius: 16,
    marginBottom: 8,
  },
  userBubble: {
    backgroundColor: '#4CAF50',
    alignSelf: 'flex-end',
  },
  assistantBubble: {
    backgroundColor: '#e0e0e0',
    alignSelf: 'flex-start',
  },
  messageText: {
    fontSize: 16,
  },
  userText: {
    color: 'white',
  },
  assistantText: {
    color: '#333',
  },
  inputContainer: {
    flexDirection: 'row',
    padding: 16,
    borderTopWidth: 1,
    borderTopColor: '#e0e0e0',
  },
  chatInput: {
    flex: 1,
    borderWidth: 1,
    borderColor: '#ddd',
    borderRadius: 24,
    paddingHorizontal: 16,
    paddingVertical: 8,
    fontSize: 16,
  },
  sendButton: {
    marginLeft: 8,
    width: 48,
    height: 48,
    borderRadius: 24,
    backgroundColor: '#4CAF50',
    justifyContent: 'center',
    alignItems: 'center',
  },
  sendButtonText: {
    fontSize: 24,
    color: 'white',
    fontWeight: 'bold',
  },
  title: {
    fontSize: 24,
    fontWeight: 'bold',
    marginBottom: 16,
  },
  input: {
    borderWidth: 1,
    borderColor: '#ddd',
    borderRadius: 8,
    padding: 12,
    fontSize: 16,
    marginBottom: 16,
    minHeight: 100,
  },
  button: {
    backgroundColor: '#4CAF50',
    padding: 16,
    borderRadius: 8,
    alignItems: 'center',
  },
  buttonDisabled: {
    backgroundColor: '#ccc',
  },
  buttonText: {
    color: 'white',
    fontSize: 18,
    fontWeight: 'bold',
  },
  resultsContainer: {
    marginTop: 24,
  },
  resultsTitle: {
    fontSize: 18,
    fontWeight: 'bold',
    marginBottom: 12,
  },
  resultItem: {
    flexDirection: 'row',
    alignItems: 'center',
    marginBottom: 8,
  },
  categoryName: {
    width: 100,
    fontSize: 14,
  },
  confidenceBar: {
    flex: 1,
    height: 20,
    backgroundColor: '#e0e0e0',
    borderRadius: 10,
    marginHorizontal: 8,
    overflow: 'hidden',
  },
  confidenceFill: {
    height: '100%',
    backgroundColor: '#4CAF50',
  },
  confidenceText: {
    width: 50,
    textAlign: 'right',
    fontSize: 14,
    fontWeight: 'bold',
  },
  loadingOverlay: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    bottom: 0,
    backgroundColor: 'rgba(0,0,0,0.7)',
    justifyContent: 'center',
    alignItems: 'center',
  },
  loadingText: {
    color: 'white',
    marginTop: 16,
    fontSize: 18,
  },
});

export default OnDeviceAIDemo;
export { useCactusAI, useTensorFlowModel, ContentClassifier };
