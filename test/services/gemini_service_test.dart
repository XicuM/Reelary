import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart';
import 'package:reelary/models/item.dart';
import 'package:reelary/services/gemini_service.dart';

void main() {
  test('uploads media, waits for processing, reads the reply and deletes the upload', () async {
    final dir = Directory.systemTemp.createTempSync('gemini_test');
    final video = File(join(dir.path, 'reel.mp4'))..writeAsBytesSync([1, 2, 3]);
    final calls = <String>[];
    var polls = 0;

    final client = MockClient((r) async {
      calls.add('${r.method} ${r.url.path}');
      expect(r.headers['x-goog-api-key'], 'key');
      final file = {'name': 'files/abc', 'uri': 'https://g/files/abc', 'mimeType': 'video/mp4'};
      switch ('${r.method} ${r.url.path}') {
        case 'POST /upload/v1beta/files':
          expect(r.headers['X-Goog-Upload-Header-Content-Type'], 'video/mp4');
          expect(r.headers['X-Goog-Upload-Header-Content-Length'], '3');
          return http.Response('', 200, headers: {'x-goog-upload-url': 'https://upload.example/session'});
        case 'POST /session':
          expect(r.bodyBytes, [1, 2, 3]);
          return http.Response(jsonEncode({'file': {...file, 'state': 'PROCESSING'}}), 200);
        case 'GET /v1beta/files/abc':
          return http.Response(jsonEncode({...file, 'state': ++polls < 2 ? 'PROCESSING' : 'ACTIVE'}), 200);
        case 'POST /v1beta/models/gemini-3.5-flash-lite:generateContent':
          final parts = jsonDecode(r.body)['contents'][0]['parts'] as List;
          expect(parts.last['file_data'], {'mime_type': 'video/mp4', 'file_uri': 'https://g/files/abc'});
          final reply = {'title': 'Ramen spot', 'places': [{'name': 'Ichiran', 'city': 'Tokyo'}]};
          return http.Response(
              jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {'text': jsonEncode(reply)}
                      ]
                    }
                  }
                ]
              }),
              200);
        case 'DELETE /v1beta/files/abc':
          return http.Response('{}', 200);
      }
      return http.Response('unexpected', 404);
    });

    final item = await GeminiService(client: client, apiKey: 'key').extract(mediaPaths: [video.path]);
    await Future<void>.delayed(Duration.zero); // Let the delete go out.

    expect(item.title, 'Ramen spot');
    expect(item.places.single.name, 'Ichiran');
    expect(item.sections, {Section.place});
    expect(calls.first, 'POST /upload/v1beta/files');
    expect(calls.last, 'DELETE /v1beta/files/abc');
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test("shows Gemini's error message", () async {
    final client = MockClient((r) async => http.Response(
        jsonEncode({
          'error': {'code': 400, 'message': 'API key not valid.'}
        }),
        400));
    expect(
      GeminiService(client: client, apiKey: 'bad').extract(mediaPaths: []),
      throwsA(predicate((e) => e.toString().contains('API key not valid.'))),
    );
  });
}
