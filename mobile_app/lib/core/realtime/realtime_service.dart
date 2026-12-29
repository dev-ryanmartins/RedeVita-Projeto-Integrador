import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

enum RealtimeStatus { disconnected, connecting, connected, reconnecting }

class RealtimeEvent {
  final String type;
  final Map<String, dynamic> data;

  const RealtimeEvent(this.type, this.data);
}

class RealtimeService {
  final Dio _dio;
  final String baseUrl;
  final Future<String?> Function() readToken;

  RealtimeService({
    required Dio dio,
    required this.baseUrl,
    required this.readToken,
  }) : _dio = dio;

  final _events = StreamController<RealtimeEvent>.broadcast();
  final _status = StreamController<RealtimeStatus>.broadcast();

  Stream<RealtimeEvent> get events => _events.stream;
  Stream<RealtimeStatus> get status => _status.stream;

  CancelToken? _cancelToken;
  Timer? _reconnectTimer;
  bool _running = false;
  int _attempt = 0;

  void start() {
    if (_running) return;
    _running = true;
    _connect();
  }

  void stop() {
    _running = false;
    _reconnectTimer?.cancel();
    _cancelToken?.cancel();
    _status.add(RealtimeStatus.disconnected);
  }

  Future<void> _connect() async {
    if (!_running) return;
    _cancelToken = CancelToken();
    _status.add(_attempt == 0 ? RealtimeStatus.connecting : RealtimeStatus.reconnecting);
    try {
      final token = await readToken();
      if (token == null || token.isEmpty) {
        _status.add(RealtimeStatus.disconnected);
        _scheduleReconnect();
        return;
      }
      final response = await _dio.get<ResponseBody>(
        '/api/v1/events',
        queryParameters: {'token': token},
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Accept': 'text/event-stream', 'Cache-Control': 'no-cache'},
        ),
        cancelToken: _cancelToken,
      );
      _attempt = 0;
      _status.add(RealtimeStatus.connected);
      await _consume(response.data!);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) return;
    } catch (_) {}
    if (_running) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _attempt++;
    final delay = Duration(seconds: (2 << (_attempt - 1).clamp(0, 4)).clamp(2, 30));
    _status.add(RealtimeStatus.reconnecting);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, _connect);
  }

  Future<void> _consume(ResponseBody body) async {
    final stream = body.stream;
    var buffer = '';
    String? eventType;
    final dataLines = <String>[];

    await for (final chunk in stream) {
      if (!_running) return;
      buffer += utf8.decode(chunk, allowMalformed: true);
      var idx = buffer.indexOf('\n');
      while (idx >= 0) {
        final line = buffer.substring(0, idx).trimRight();
        buffer = buffer.substring(idx + 1);
        if (line.isEmpty) {
          if (dataLines.isNotEmpty) {
            try {
              final data = jsonDecode(dataLines.join('\n'));
              _events.add(RealtimeEvent(
                eventType ?? 'message',
                data is Map<String, dynamic> ? data : {'valor': data},
              ));
            } catch (_) {}
          }
          eventType = null;
          dataLines.clear();
        } else if (line.startsWith(':')) {
          continue;
        } else if (line.startsWith('event:')) {
          eventType = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          dataLines.add(line.substring(5).trimLeft());
        } else if (line.startsWith('retry:')) {
          continue;
        }
        idx = buffer.indexOf('\n');
      }
    }
  }

  void dispose() {
    stop();
    _events.close();
    _status.close();
  }
}
