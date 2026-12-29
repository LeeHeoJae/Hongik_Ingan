import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 학교 서버가 아닌 앱 서버(`/api/*`)를 호출하는 클라이언트.
Dio createAppApiClient() => Dio(
  BaseOptions(
    baseUrl: kIsWeb
        ? ''
        : const String.fromEnvironment(
            'VOTE_API_BASE_URL',
            defaultValue: 'https://hongik-ingan.vercel.app',
          ),
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
  ),
);
