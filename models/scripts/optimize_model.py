#!/usr/bin/env python3
"""
Скрипт оптимизации моделей для on-device deployment
Включает квантизацию, pruning и конвертацию в мобильные форматы
"""

import tensorflow as tf
import numpy as np
import argparse
import os
from pathlib import Path
from typing import Tuple, Optional, List
import coremltools as ct
import onnx
from onnxruntime.quantization import quantize_dynamic, QuantType

class MobileModelOptimizer:
    """Класс для оптимизации моделей под мобильные устройства"""
    
    def __init__(self, model_path: str):
        """
        Args:
            model_path: Путь к исходной модели (Keras, SavedModel или ONNX)
        """
        self.model_path = Path(model_path)
        self.model = None
        self.model_type = self._detect_model_type()
        self._load_model()
        
    def _detect_model_type(self) -> str:
        """Определение типа модели по расширению"""
        suffix = self.model_path.suffix.lower()
        if suffix in ['.h5', '.keras']:
            return 'keras'
        elif suffix == '.onnx':
            return 'onnx'
        elif self.model_path.is_dir():
            return 'saved_model'
        else:
            raise ValueError(f"Неподдерживаемый формат модели: {suffix}")
    
    def _load_model(self):
        """Загрузка модели в зависимости от типа"""
        if self.model_type == 'keras':
            self.model = tf.keras.models.load_model(self.model_path)
        elif self.model_type == 'saved_model':
            self.model = tf.saved_model.load(str(self.model_path))
        elif self.model_type == 'onnx':
            self.model = onnx.load(str(self.model_path))
    
    def quantize_tflite(
        self,
        output_path: str,
        quantization_type: str = 'dynamic',
        representative_data: Optional[np.ndarray] = None
    ) -> str:
        """
        Квантизация модели для TensorFlow Lite
        
        Args:
            output_path: Путь для сохранения квантизованной модели
            quantization_type: Тип квантизации ('dynamic', 'int8', 'float16')
            representative_data: Данные для калибровки (для int8)
        
        Returns:
            Путь к сохраненной модели
        """
        if self.model_type == 'onnx':
            raise ValueError("Для ONNX моделей используйте quantize_onnx()")
        
        converter = tf.lite.TFLiteConverter.from_keras_model(self.model)
        
        if quantization_type == 'dynamic':
            # Dynamic range quantization - самый простой метод
            converter.optimizations = [tf.lite.Optimize.DEFAULT]
            print("Применяем dynamic range квантизацию (4x меньше размер)")
            
        elif quantization_type == 'float16':
            # Float16 квантизация
            converter.optimizations = [tf.lite.Optimize.DEFAULT]
            converter.target_spec.supported_types = [tf.float16]
            print("Применяем float16 квантизацию (2x меньше размер)")
            
        elif quantization_type == 'int8':
            # Full integer quantization - требует representative dataset
            if representative_data is None:
                raise ValueError("Для int8 квантизации требуется representative_data")
            
            converter.optimizations = [tf.lite.Optimize.DEFAULT]
            converter.representative_dataset = self._create_representative_dataset(
                representative_data
            )
            
            # Только int8 операции
            converter.target_spec.supported_ops = [
                tf.lite.OpsSet.TFLITE_BUILTINS_INT8
            ]
            converter.inference_input_type = tf.int8
            converter.inference_output_type = tf.int8
            print("Применяем full int8 квантизацию (4x меньше, быстрее)")
        
        # Конвертация
        tflite_model = converter.convert()
        
        # Сохранение
        output_file = Path(output_path)
        output_file.write_bytes(tflite_model)
        
        # Статистика
        original_size = self._get_model_size()
        new_size = output_file.stat().st_size
        compression_ratio = original_size / new_size
        
        print(f"✅ Модель сохранена: {output_file}")
        print(f"📊 Размер: {original_size/1e6:.1f}MB → {new_size/1e6:.1f}MB")
        print(f"📈 Сжатие: {compression_ratio:.1f}x")
        
        return str(output_file)
    
    def quantize_onnx(
        self,
        output_path: str,
        quantization_type: str = 'dynamic'
    ) -> str:
        """
        Квантизация ONNX модели
        
        Args:
            output_path: Путь для сохранения
            quantization_type: Тип квантизации ('dynamic', 'static')
        
        Returns:
            Путь к сохраненной модели
        """
        if self.model_type != 'onnx':
            raise ValueError("Этот метод только для ONNX моделей")
        
        if quantization_type == 'dynamic':
            quantize_dynamic(
                str(self.model_path),
                output_path,
                weight_type=QuantType.QInt8
            )
            print("✅ ONNX модель квантизована (dynamic int8)")
        else:
            # Static quantization требует калибровочных данных
            raise NotImplementedError("Static квантизация пока не реализована")
        
        return output_path
    
    def convert_to_coreml(
        self,
        output_path: str,
        minimum_deployment_target: str = 'iOS16'
    ) -> str:
        """
        Конвертация в Core ML формат для iOS
        
        Args:
            output_path: Путь для сохранения .mlmodel
            minimum_deployment_target: Минимальная версия iOS
        
        Returns:
            Путь к сохраненной модели
        """
        if self.model_type == 'onnx':
            # Конвертация из ONNX
            mlmodel = ct.converters.onnx.convert(
                model=str(self.model_path),
                minimum_deployment_target=ct.target.iOS16
            )
        else:
            # Конвертация из TensorFlow
            mlmodel = ct.converters.tensorflow.convert(
                model=self.model,
                minimum_deployment_target=ct.target.iOS16
            )
        
        # Оптимизация для Neural Engine
        mlmodel = self._optimize_for_neural_engine(mlmodel)
        
        # Сохранение
        mlmodel.save(output_path)
        print(f"✅ Core ML модель сохранена: {output_path}")
        
        return output_path
    
    def apply_pruning(
        self,
        target_sparsity: float = 0.5,
        fine_tune_epochs: int = 5
    ) -> tf.keras.Model:
        """
        Применение pruning для уменьшения размера модели
        
        Args:
            target_sparsity: Целевая разреженность (0.5 = 50% весов обнулены)
            fine_tune_epochs: Количество эпох для fine-tuning
        
        Returns:
            Pruned модель
        """
        import tensorflow_model_optimization as tfmot
        
        if self.model_type != 'keras':
            raise ValueError("Pruning доступен только для Keras моделей")
        
        # Настройка pruning
        pruning_params = {
            'pruning_schedule': tfmot.sparsity.keras.PolynomialDecay(
                initial_sparsity=0.30,
                final_sparsity=target_sparsity,
                begin_step=2000,
                end_step=4000
            )
        }
        
        # Применение pruning к модели
        pruned_model = tfmot.sparsity.keras.prune_low_magnitude(
            self.model, **pruning_params
        )
        
        # Компиляция
        pruned_model.compile(
            optimizer='adam',
            loss=self.model.loss,
            metrics=self.model.metrics
        )
        
        print(f"✅ Pruning применен (sparsity: {target_sparsity*100}%)")
        
        return pruned_model
    
    def knowledge_distillation(
        self,
        student_model: tf.keras.Model,
        train_data: tf.data.Dataset,
        temperature: float = 4.0,
        alpha: float = 0.7,
        epochs: int = 10
    ) -> tf.keras.Model:
        """
        Knowledge Distillation для создания меньшей модели
        
        Args:
            student_model: Маленькая модель-ученик
            train_data: Данные для обучения
            temperature: Температура для soft targets
            alpha: Вес distillation loss
            epochs: Количество эпох обучения
        
        Returns:
            Обученная student модель
        """
        
        class DistillationLoss(tf.keras.losses.Loss):
            def __init__(self, teacher_model, temperature, alpha):
                super().__init__()
                self.teacher = teacher_model
                self.temperature = temperature
                self.alpha = alpha
                self.student_loss = tf.keras.losses.SparseCategoricalCrossentropy(
                    from_logits=True
                )
                
            def call(self, y_true, y_pred):
                # Предсказания учителя
                teacher_preds = self.teacher(y_pred, training=False)
                
                # Soft targets
                teacher_soft = tf.nn.softmax(teacher_preds / self.temperature)
                student_soft = tf.nn.softmax(y_pred / self.temperature)
                
                # KL divergence loss
                distillation_loss = tf.keras.losses.KLDivergence()(
                    teacher_soft, student_soft
                ) * (self.temperature ** 2)
                
                # Student loss
                student_loss = self.student_loss(y_true, y_pred)
                
                # Combined loss
                return self.alpha * distillation_loss + (1 - self.alpha) * student_loss
        
        # Настройка обучения
        student_model.compile(
            optimizer=tf.keras.optimizers.Adam(learning_rate=0.001),
            loss=DistillationLoss(self.model, temperature, alpha),
            metrics=['accuracy']
        )
        
        # Обучение
        history = student_model.fit(
            train_data,
            epochs=epochs,
            callbacks=[
                tf.keras.callbacks.EarlyStopping(patience=3),
                tf.keras.callbacks.ReduceLROnPlateau(factor=0.5, patience=2)
            ]
        )
        
        print(f"✅ Knowledge Distillation завершена")
        print(f"📊 Финальная точность: {history.history['accuracy'][-1]:.3f}")
        
        return student_model
    
    def benchmark_inference(
        self,
        model_path: str,
        input_shape: Tuple[int, ...],
        num_runs: int = 100
    ) -> dict:
        """
        Бенчмаркинг скорости инференса
        
        Args:
            model_path: Путь к модели для тестирования
            input_shape: Форма входных данных
            num_runs: Количество прогонов
        
        Returns:
            Словарь с метриками производительности
        """
        import time
        
        # Загрузка модели для тестирования
        if model_path.endswith('.tflite'):
            interpreter = tf.lite.Interpreter(model_path=model_path)
            interpreter.allocate_tensors()
            
            # Подготовка данных
            input_details = interpreter.get_input_details()
            output_details = interpreter.get_output_details()
            
            # Генерация тестовых данных
            test_input = np.random.random(input_shape).astype(np.float32)
            
            # Прогрев
            for _ in range(10):
                interpreter.set_tensor(input_details[0]['index'], test_input)
                interpreter.invoke()
            
            # Бенчмарк
            times = []
            for _ in range(num_runs):
                start = time.perf_counter()
                interpreter.set_tensor(input_details[0]['index'], test_input)
                interpreter.invoke()
                output = interpreter.get_tensor(output_details[0]['index'])
                end = time.perf_counter()
                times.append((end - start) * 1000)  # в миллисекундах
        
        else:
            # Для обычных моделей
            model = tf.keras.models.load_model(model_path)
            test_input = np.random.random((1,) + input_shape).astype(np.float32)
            
            # Прогрев
            for _ in range(10):
                _ = model(test_input, training=False)
            
            # Бенчмарк
            times = []
            for _ in range(num_runs):
                start = time.perf_counter()
                _ = model(test_input, training=False)
                end = time.perf_counter()
                times.append((end - start) * 1000)
        
        # Статистика
        results = {
            'mean_ms': np.mean(times),
            'median_ms': np.median(times),
            'std_ms': np.std(times),
            'min_ms': np.min(times),
            'max_ms': np.max(times),
            'p95_ms': np.percentile(times, 95),
            'p99_ms': np.percentile(times, 99),
            'throughput_fps': 1000 / np.mean(times)
        }
        
        print("\n📊 Результаты бенчмарка:")
        print(f"  Среднее время: {results['mean_ms']:.2f}ms")
        print(f"  Медиана: {results['median_ms']:.2f}ms")
        print(f"  P95: {results['p95_ms']:.2f}ms")
        print(f"  P99: {results['p99_ms']:.2f}ms")
        print(f"  Throughput: {results['throughput_fps']:.1f} FPS")
        
        return results
    
    def _create_representative_dataset(self, data: np.ndarray):
        """Создание representative dataset для int8 квантизации"""
        def representative_dataset():
            for i in range(min(100, len(data))):
                yield [data[i:i+1].astype(np.float32)]
        return representative_dataset
    
    def _get_model_size(self) -> int:
        """Получение размера исходной модели"""
        if self.model_path.is_file():
            return self.model_path.stat().st_size
        else:
            # Для SavedModel суммируем размеры всех файлов
            total = 0
            for path in self.model_path.rglob('*'):
                if path.is_file():
                    total += path.stat().st_size
            return total
    
    def _optimize_for_neural_engine(self, mlmodel):
        """Оптимизация Core ML модели для Apple Neural Engine"""
        # Здесь можно добавить специфичные оптимизации
        return mlmodel


def main():
    parser = argparse.ArgumentParser(
        description='Оптимизация моделей для on-device deployment'
    )
    parser.add_argument('model', help='Путь к исходной модели')
    parser.add_argument('--output', '-o', required=True, help='Путь для сохранения')
    parser.add_argument(
        '--format',
        choices=['tflite', 'coreml', 'onnx'],
        default='tflite',
        help='Целевой формат'
    )
    parser.add_argument(
        '--quantization',
        choices=['dynamic', 'int8', 'float16', 'none'],
        default='dynamic',
        help='Тип квантизации'
    )
    parser.add_argument(
        '--pruning',
        type=float,
        help='Применить pruning с указанной sparsity (0.0-1.0)'
    )
    parser.add_argument(
        '--benchmark',
        action='store_true',
        help='Запустить бенчмарк после оптимизации'
    )
    
    args = parser.parse_args()
    
    # Инициализация оптимизатора
    optimizer = MobileModelOptimizer(args.model)
    
    # Применение pruning если указано
    if args.pruning:
        print(f"Применяем pruning (sparsity: {args.pruning})")
        optimizer.model = optimizer.apply_pruning(target_sparsity=args.pruning)
    
    # Конвертация в целевой формат
    if args.format == 'tflite':
        output_path = optimizer.quantize_tflite(
            args.output,
            quantization_type=args.quantization
        )
    elif args.format == 'coreml':
        output_path = optimizer.convert_to_coreml(args.output)
    elif args.format == 'onnx':
        if args.quantization != 'none':
            output_path = optimizer.quantize_onnx(
                args.output,
                quantization_type=args.quantization
            )
        else:
            print("ONNX модель сохранена без изменений")
            output_path = args.output
    
    # Бенчмарк если указано
    if args.benchmark:
        print("\n🚀 Запускаем бенчмарк...")
        # Примерная форма входа - нужно адаптировать под конкретную модель
        optimizer.benchmark_inference(
            output_path,
            input_shape=(224, 224, 3),
            num_runs=100
        )
    
    print(f"\n✅ Готово! Оптимизированная модель: {output_path}")


if __name__ == '__main__':
    main()
