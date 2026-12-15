import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/widgets/common/lambe_icon_widget.dart';

class _MockSvgHttpOverrides extends HttpOverrides {
  final List<Uri> requestedUris = [];

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockHttpClient(requestedUris);
  }
}

class _MockHttpClient implements HttpClient {
  _MockHttpClient(this._requestedUris);

  final List<Uri> _requestedUris;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    _requestedUris.add(url);
    return _MockHttpClientRequest();
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  int contentLength = -1;

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void forEach(void Function(String name, List<String> values) action) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  static final List<int> _svgBytes = utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M4 4L20 20"/></svg>',
  );

  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  int get statusCode => HttpStatus.ok;

  @override
  String get reasonPhrase => 'OK';

  @override
  bool get isRedirect => false;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  bool get persistentConnection => false;

  @override
  int get contentLength => _svgBytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_svgBytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('LucideIconMapper', () {
    test('resolves local known icons without hitting CDN', () {
      expect(
        LucideIconMapper.lookupLocal('scissors'),
        Icons.content_cut_rounded,
      );
      expect(
        LucideIconMapper.lookupLocal('flower-2'),
        Icons.local_florist_rounded,
      );
      expect(
        LucideIconMapper.lookupLocal('layout_grid'),
        Icons.grid_view_rounded,
      );
    });

    test('returns null from lookupLocal for unmapped Lucide icons', () {
      expect(LucideIconMapper.lookupLocal('toothbrush_sparkles'), isNull);
      expect(LucideIconMapper.lookupLocal('toothbrush-sparkles'), isNull);
    });

    test('normalizes Lucide icon names and URLs to kebab-case', () {
      expect(
        LucideIconMapper.toLucideKebabName('toothbrush_sparkles'),
        'toothbrush-sparkles',
      );
      expect(
        LucideIconMapper.toLucideKebabName('toothbrush-sparkles'),
        'toothbrush-sparkles',
      );
      expect(
        LucideIconMapper.toLucideKebabName('ToothbrushSparkles'),
        'toothbrush-sparkles',
      );
      expect(
        LucideIconMapper.toLucideKebabName(
          'https://lucide.dev/icons/toothbrush-sparkles',
        ),
        'toothbrush-sparkles',
      );
      expect(LucideIconMapper.toLucideKebabName(''), isNull);
      expect(LucideIconMapper.toLucideKebabName('???'), isNull);
    });

    test('builds valid jsDelivr lucide-static SVG URL', () {
      expect(
        LucideIconMapper.lucideCdnUrl('toothbrush-sparkles'),
        'https://cdn.jsdelivr.net/npm/lucide-static@latest/icons/toothbrush-sparkles.svg',
      );
    });
  });

  group('LambeIconWidget', () {
    late _MockSvgHttpOverrides mockHttp;

    setUp(() {
      svg.cache.clear();
      mockHttp = _MockSvgHttpOverrides();
      HttpOverrides.global = mockHttp;
    });

    tearDown(() {
      HttpOverrides.global = null;
    });

    testWidgets('renders local Material Icon for mapped icon codes', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LambeIconWidget(iconStr: 'scissors')),
        ),
      );

      expect(find.byIcon(Icons.content_cut_rounded), findsOneWidget);
      expect(find.byType(SvgPicture), findsNothing);
      expect(mockHttp.requestedUris, isEmpty);
    });

    testWidgets('loads Lucide SVG from CDN for unmapped icon codes', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LambeIconWidget(iconStr: 'toothbrush_sparkles'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsOneWidget);
      expect(
        mockHttp.requestedUris.map((u) => u.toString()),
        contains(
          'https://cdn.jsdelivr.net/npm/lucide-static@latest/icons/toothbrush-sparkles.svg',
        ),
      );
    });

    testWidgets('loads Lucide SVG when given a lucide.dev icon URL', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LambeIconWidget(
              iconStr: 'https://lucide.dev/icons/toothbrush-sparkles',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsOneWidget);
      expect(
        mockHttp.requestedUris.map((u) => u.toString()),
        contains(
          'https://cdn.jsdelivr.net/npm/lucide-static@latest/icons/toothbrush-sparkles.svg',
        ),
      );
    });
  });
}
