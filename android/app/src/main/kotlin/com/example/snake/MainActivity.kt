package com.example.snake

import io.flutter.embedding.android.FlutterActivity

/**
 * Натива у игры нет. Раньше здесь был канал, по которому игра спрашивала,
 * рисует ли Impeller через OpenGL, — чтобы там уйти на процессор: кадр
 * аппаратного пути выходил зеркальным. Теперь движок сам меряет разворот
 * кадра и учитывает его, и видеокарта работает и на OpenGL (втрое быстрее
 * процессора на слабых телефонах).
 */
class MainActivity : FlutterActivity()
