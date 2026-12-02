import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/portal_prefs.dart';
import 'niti_reader_screen.dart';
import 'portal_settings_screen.dart';

/// Yeh script page ke shuru hone par hi lag jaati hai.
///
/// Kaam: notification prompt band, download rokna, media stream tracking aur
/// top frame se activity signal bhejna. Har hissa apne try/catch mein bandha
/// hai taaki ek fail hone par baaki chalta rahe.
const String _guardScriptSource = r'''
(function () {
  try {
    try {
      var denyWord = 'denied';
      var FakeNotification = function () {
        this.permission = denyWord;
        this.requestPermission = function () { return Promise.resolve(denyWord); };
      };
      try { window.Notification = FakeNotification; } catch (e) {}
      try {
        if (window.Notification) {
          try { Object.defineProperty(window.Notification, 'permission', { get: function () { return denyWord; } }); } catch (e) {}
          try { window.Notification.requestPermission = function () { return Promise.resolve(denyWord); }; } catch (e) {}
        }
      } catch (e) {}
    } catch (e) {}

    try {
      if (window.ServiceWorkerRegistration && window.ServiceWorkerRegistration.prototype) {
        window.ServiceWorkerRegistration.prototype.showNotification = function () { return Promise.resolve(); };
      }
    } catch (e) {}

    try {
      document.addEventListener('click', function (ev) {
        try {
          var node = ev.target;
          while (node && node.tagName !== 'A') { node = node.parentNode; }
          if (node && node.tagName === 'A' && node.hasAttribute && node.hasAttribute('download')) {
            ev.preventDefault();
            ev.stopPropagation();
          }
        } catch (e) {}
      }, true);
    } catch (e) {}

    try {
      var patchAnchorClick = function () {
        try {
          var sample = document.querySelector('a[href]');
          if (!sample) { return; }
          var proto = Object.getPrototypeOf(sample);
          if (!proto || proto.__noDownload) { return; }
          var originalClick = proto.click;
          proto.click = function () {
            try { if (this.hasAttribute && this.hasAttribute('download')) { return; } } catch (e) {}
            return originalClick.apply(this, arguments);
          };
          proto.__noDownload = true;
        } catch (e) {}
      };
      document.addEventListener('DOMContentLoaded', patchAnchorClick, true);
      setTimeout(patchAnchorClick, 1000);
      setTimeout(patchAnchorClick, 3000);
    } catch (e) {}

    try {
      window.__activeStreams = [];
      if (navigator.mediaDevices && navigator.mediaDevices.getUserMedia) {
        var originalGum = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
        navigator.mediaDevices.getUserMedia = function (constraints) {
          return originalGum(constraints).then(function (stream) {
            try { window.__activeStreams.push(stream); } catch (e) {}
            return stream;
          });
        };
      }
    } catch (e) {}

    try {
      window.__killStreams = function () {
        try {
          for (var i = 0; i < window.__activeStreams.length; i++) {
            try {
              var stream = window.__activeStreams[i];
              if (stream && stream.getTracks) {
                var tracks = stream.getTracks();
                for (var j = 0; j < tracks.length; j++) {
                  try { tracks[j].stop(); } catch (e) {}
                }
              }
            } catch (e) {}
          }
          window.__activeStreams = [];
        } catch (e) {}
        try {
          var nodes = document.querySelectorAll('audio, video');
          for (var k = 0; k < nodes.length; k++) {
            try {
              nodes[k].pause();
              nodes[k].muted = true;
              nodes[k].srcObject = null;
            } catch (e) {}
          }
        } catch (e) {}
      };
    } catch (e) {}

    try {
      if (window === window.top) {
        var lastSignal = 0;
        var sendSignal = function () {
          try {
            var now = Date.now();
            if (now - lastSignal < 3000) { return; }
            lastSignal = now;
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('portalActivity');
            }
          } catch (e) {}
        };
        document.addEventListener('keydown', sendSignal, true);
        document.addEventListener('input', sendSignal, true);
      }
    } catch (e) {}

    try {
      setInterval(function () {
        try {
          var live = false;
          for (var i = 0; i < window.__activeStreams.length; i++) {
            try {
              var stream = window.__activeStreams[i];
              if (stream && stream.getTracks) {
                var tracks = stream.getTracks();
                for (var j = 0; j < tracks.length; j++) {
                  if (tracks[j].readyState === 'live') { live = true; }
                }
              }
            } catch (e) {}
          }
          if (!live) {
            var nodes = document.querySelectorAll('audio, video');
            for (var k = 0; k < nodes.length; k++) {
              if (nodes[k].srcObject) { live = true; }
            }
          }
          if (live && window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
            window.flutter_inappwebview.callHandler('portalActivity');
          }
        } catch (e) {}
      }, 5000);
    } catch (e) {}
  } catch (e) {}
})();
''';

/// Portal ka poora parda: in-app web view, turant nikalne ke 10 trigger aur
/// native suraksha taur.
class WebPortalScreen extends StatefulWidget {
  const WebPortalScreen({super.key});

  @override
  State<WebPortalScreen> createState() => _WebPortalScreenState();
}

class _WebPortalScreenState extends State<WebPortalScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _guard =
      MethodChannel('com.desi.chanakya_niti/system_guard');

  static const String _portalUrl = 'https://web.telegram.org/k/';

  static const String _mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const int _sensorGraceMs = 800;
  static const int _shakeMinGapMs = 80;
  static const int _shakeMaxGapMs = 450;

  // Web view halat
  InAppWebViewController? _controller;
  Key _webViewKey = UniqueKey();
  double _progress = 0;
  bool _hasError = false;
  bool _renderGone = false;

  // Guard switches
  bool _isSettingsOpen = false;
  bool _isSystemDialogOpen = false;
  bool _isSwitching = false;

  // Prefs se aane wale switches
  int _autoLockSeconds = PortalPrefs.defaultAutoLockSeconds;
  double _shakeThreshold = PortalPrefs.defaultShakeThreshold;
  double _dotOpacity = PortalPrefs.defaultDotOpacity;
  double _dotTopOffset = PortalPrefs.defaultDotTopOffset;
  bool _flipLockEnabled = true;
  bool _volumeDoubleEnabled = true;
  bool _twoFingerEnabled = true;
  bool _threeFingerEnabled = true;
  bool _focusLossEnabled = true;
  bool _backButtonLockEnabled = false;
  bool _clearCacheOnSwitch = false;

  // Sensors
  StreamSubscription<UserAccelerometerEvent>? _userAccelSub;
  StreamSubscription<AccelerometerEvent>? _accelFallbackSub;
  StreamSubscription<AccelerometerEvent>? _accelFlipSub;

  // Samay tracking
  Timer? _inactivityTimer;
  DateTime? _sensorStartAt;
  DateTime? _lastShakeSpikeAt;
  DateTime? _lastUprightAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _guard.setMethodCallHandler(_onNativeCall);
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _guard.setMethodCallHandler(null);
    _cancelSensors();
    _inactivityTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isSwitching || _isSystemDialogOpen) {
      return;
    }
    // resumed aur inactive ke alawa har background halat par turant niklo
    // (paused, detached aur unke beech ka background step).
    if (state != AppLifecycleState.resumed &&
        state != AppLifecycleState.inactive) {
      _instantExit();
    }
  }

  // ---------------------------------------------------------------------------
  // Shuruaat aur settings sync
  // ---------------------------------------------------------------------------

  Future<void> _bootstrap() async {
    await _reloadPrefs();
    await _syncTriggerFlags();
    await _invoke('setPortalActive', true);
    await _invoke('setSecureFlag', true);
    await _invoke('setKeepScreenOn', true);
    if (!mounted) {
      return;
    }
    _startSensors();
    _resetInactivityTimer();
  }

  Future<void> _reloadPrefs() async {
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final PortalPrefs prefs = PortalPrefs(sp);
    if (!mounted) {
      return;
    }
    setState(() => _applyPrefs(prefs));
  }

  void _applyPrefs(PortalPrefs prefs) {
    _autoLockSeconds = prefs.autoLockSeconds;
    _shakeThreshold = prefs.shakeThreshold;
    _dotOpacity = prefs.dotOpacity;
    _dotTopOffset = prefs.dotTopOffset;
    _flipLockEnabled = prefs.flipLockEnabled;
    _volumeDoubleEnabled = prefs.volumeDoubleEnabled;
    _twoFingerEnabled = prefs.twoFingerEnabled;
    _threeFingerEnabled = prefs.threeFingerEnabled;
    _focusLossEnabled = prefs.focusLossEnabled;
    _backButtonLockEnabled = prefs.backButtonLockEnabled;
    _clearCacheOnSwitch = prefs.clearCacheOnSwitch;
  }

  Future<void> _syncTriggerFlags() async {
    await _invoke('syncTriggerFlags', <String, dynamic>{
      'twoFingerEnabled': _twoFingerEnabled,
      'threeFingerEnabled': _threeFingerEnabled,
      'volumeDoubleEnabled': _volumeDoubleEnabled,
    });
  }

  Future<void> _invoke(String method, [dynamic args]) async {
    try {
      await _guard.invokeMethod<void>(method, args);
    } catch (_) {
      // Native side na ho to chup-chaap aage badho.
    }
  }

  // ---------------------------------------------------------------------------
  // Native events
  // ---------------------------------------------------------------------------

  Future<dynamic> _onNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onSystemDialogChanged':
        _isSystemDialogOpen = call.arguments == true;
        if (!_isSystemDialogOpen) {
          _resetInactivityTimer();
        }
        break;
      case 'focusLost':
        if (_focusLossEnabled && !_isSystemDialogOpen && !_isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'nativeTouchActivity':
        _resetInactivityTimer();
        break;
      case 'threeFingerTap':
        if (_threeFingerEnabled && !_isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'twoFingerSwipe':
        if (_twoFingerEnabled && !_isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'volumeDoublePress':
        if (_volumeDoubleEnabled && !_isSettingsOpen) {
          _instantExit();
        }
        break;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Sensors (shake + face-down flip)
  // ---------------------------------------------------------------------------

  void _startSensors() {
    _cancelSensors();
    _sensorStartAt = DateTime.now();
    _lastShakeSpikeAt = null;
    _lastUprightAt = null;
    _listenShake();

    try {
      _accelFlipSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.normalInterval,
      ).listen(
        _onFlipEvent,
        onError: (_) {},
        cancelOnError: false,
      );
    } catch (_) {
      // Sensor na mile to chhod do.
    }
  }

  void _listenShake() {
    try {
      _userAccelSub = userAccelerometerEventStream(
        samplingPeriod: SensorInterval.normalInterval,
      ).listen(
        _onUserAccelEvent,
        onError: (_) => _listenShakeFallback(),
        cancelOnError: false,
      );
    } catch (_) {
      _listenShakeFallback();
    }
  }

  void _listenShakeFallback() {
    if (_accelFallbackSub != null) {
      return;
    }
    try {
      _accelFallbackSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.normalInterval,
      ).listen(
        (AccelerometerEvent event) {
          if (_isSwitching || _isSettingsOpen) {
            return;
          }
          final double magnitude =
              sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
          _evaluateShake((magnitude - 9.81).abs());
        },
        onError: (_) {},
        cancelOnError: false,
      );
    } catch (_) {
      // Sensor na mile to chhod do.
    }
  }

  void _cancelSensors() {
    _userAccelSub?.cancel();
    _userAccelSub = null;
    _accelFallbackSub?.cancel();
    _accelFallbackSub = null;
    _accelFlipSub?.cancel();
    _accelFlipSub = null;
  }

  bool get _inSensorGrace {
    final DateTime? start = _sensorStartAt;
    if (start == null) {
      return true;
    }
    return DateTime.now().difference(start).inMilliseconds < _sensorGraceMs;
  }

  void _onUserAccelEvent(UserAccelerometerEvent event) {
    if (_isSwitching || _isSettingsOpen) {
      return;
    }
    final double magnitude =
        sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
    _evaluateShake(magnitude);
  }

  void _evaluateShake(double value) {
    if (_inSensorGrace || value < _shakeThreshold) {
      return;
    }
    final DateTime now = DateTime.now();
    final DateTime? last = _lastShakeSpikeAt;
    if (last == null) {
      _lastShakeSpikeAt = now;
      return;
    }
    final int gap = now.difference(last).inMilliseconds;
    if (gap > _shakeMaxGapMs) {
      _lastShakeSpikeAt = now;
      return;
    }
    if (gap >= _shakeMinGapMs) {
      _lastShakeSpikeAt = null;
      _instantExit();
    }
    // gap bahut chhota ho to doosre spike ka intezaar rakho.
  }

  void _onFlipEvent(AccelerometerEvent event) {
    if (!_flipLockEnabled || _isSwitching || _isSettingsOpen || _inSensorGrace) {
      return;
    }
    final DateTime now = DateTime.now();
    if (event.z > -1.0) {
      _lastUprightAt = now;
      return;
    }
    final bool flatDown =
        event.z < -8.5 && event.x.abs() < 4.5 && event.y.abs() < 4.5;
    if (!flatDown) {
      return;
    }
    final DateTime? upright = _lastUprightAt;
    if (upright != null &&
        now.difference(upright).inMilliseconds <= 1500) {
      _lastUprightAt = null;
      _instantExit();
    }
  }

  // ---------------------------------------------------------------------------
  // Inactivity timer
  // ---------------------------------------------------------------------------

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    if (_isSwitching || _isSettingsOpen || _isSystemDialogOpen) {
      return;
    }
    _inactivityTimer = Timer(
      Duration(seconds: _autoLockSeconds),
      _instantExit,
    );
  }

  // ---------------------------------------------------------------------------
  // Turant nikalne wala kaam
  // ---------------------------------------------------------------------------

  Future<void> _instantExit() async {
    if (_isSwitching) {
      return;
    }
    _isSwitching = true;

    _cancelSensors();
    _inactivityTimer?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();

    final InAppWebViewController? controller = _controller;
    try {
      controller?.evaluateJavascript(
        source: 'try{window.__killStreams&&window.__killStreams();}catch(e){}',
      );
    } catch (_) {}
    try {
      controller?.loadUrl(
        urlRequest: URLRequest(url: WebUri('about:blank')),
      );
    } catch (_) {}

    await _invoke('setPortalActive', false);
    await _invoke('instantCleanup');
    await _invoke('setKeepScreenOn', false);

    if (_clearCacheOnSwitch) {
      try {
        await InAppWebViewController.clearAllCache();
      } catch (_) {}
    }

    if (!mounted) {
      return;
    }
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => const NitiReaderScreen(isAlibiMode: true),
      ),
      (Route<dynamic> route) => false,
    );
  }

  // ---------------------------------------------------------------------------
  // Settings parda
  // ---------------------------------------------------------------------------

  Future<void> _openSettings() async {
    if (_isSwitching) {
      return;
    }
    _isSettingsOpen = true;
    _cancelSensors();
    _inactivityTimer?.cancel();

    String? result;
    try {
      result = await Navigator.of(context, rootNavigator: true).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => PortalSettingsScreen(controller: _controller),
        ),
      );
    } catch (_) {
      result = null;
    }

    _isSettingsOpen = false;

    if (result == 'reset') {
      await _instantExit();
      return;
    }

    await _reloadPrefs();
    await _syncTriggerFlags();
    await _invoke('setPortalActive', true);
    if (!_isSwitching) {
      _startSensors();
    }
    _resetInactivityTimer();
    if (result == 'reload') {
      try {
        await _controller?.loadUrl(
          urlRequest: URLRequest(url: WebUri(_portalUrl)),
        );
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // Back button
  // ---------------------------------------------------------------------------

  void _onPopInvoked(bool didPop, Object? result) {
    if (didPop || _isSwitching) {
      return;
    }
    if (_backButtonLockEnabled) {
      _instantExit();
      return;
    }
    _goBackOrStay();
  }

  Future<void> _goBackOrStay() async {
    final InAppWebViewController? controller = _controller;
    if (controller == null) {
      return;
    }
    try {
      if (await controller.canGoBack()) {
        await controller.goBack();
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Web view callbacks
  // ---------------------------------------------------------------------------

  Future<PermissionResponse?> _onPermissionRequest(
    InAppWebViewController controller,
    PermissionRequest request,
  ) async {
    final List<PermissionResourceType> resources = request.resources;
    bool wantsCamera = false;
    bool wantsMic = false;
    for (final PermissionResourceType resource in resources) {
      final String token = resource.toString().toUpperCase();
      if (token.contains('CAMERA') || token.contains('VIDEO')) {
        wantsCamera = true;
      }
      if (token.contains('MICROPHONE') || token.contains('AUDIO')) {
        wantsMic = true;
      }
    }
    if (!wantsCamera && !wantsMic) {
      return null;
    }

    bool granted = true;
    bool dialogMarked = false;

    if (wantsCamera) {
      PermissionStatus status = await Permission.camera.status;
      if (!status.isGranted) {
        if (!dialogMarked) {
          await _invoke('markSystemDialogActive', true);
          dialogMarked = true;
        }
        status = await Permission.camera.request();
      }
      if (!status.isGranted) {
        granted = false;
      }
    }

    if (wantsMic) {
      PermissionStatus status = await Permission.microphone.status;
      if (!status.isGranted) {
        if (!dialogMarked) {
          await _invoke('markSystemDialogActive', true);
          dialogMarked = true;
        }
        status = await Permission.microphone.request();
      }
      if (!status.isGranted) {
        granted = false;
      }
    }

    if (dialogMarked) {
      await _invoke('markSystemDialogActive', false);
    }

    return PermissionResponse(
      resources: resources,
      action: granted
          ? PermissionResponseAction.GRANT
          : PermissionResponseAction.DENY,
    );
  }

  InAppWebViewSettings get _webViewSettings => InAppWebViewSettings(
        userAgent: _mobileUserAgent,
        javaScriptEnabled: true,
        isInspectable: false,
        domStorageEnabled: true,
        databaseEnabled: true,
        cacheEnabled: true,
        thirdPartyCookiesEnabled: true,
        allowsInlineMediaPlayback: true,
        mediaPlaybackRequiresUserGesture: false,
        javaScriptCanOpenWindowsAutomatically: true,
        supportMultipleWindows: true,
        useHybridComposition: true,
        supportZoom: false,
        builtInZoomControls: false,
        allowFileAccess: false,
        allowContentAccess: true,
        mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
      );

  void _retryLoad() {
    setState(() {
      _hasError = false;
    });
    try {
      _controller?.loadUrl(urlRequest: URLRequest(url: WebUri(_portalUrl)));
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onPopInvoked,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: _buildWebView()),
              if (_progress < 100) _buildProgressBar(),
              if (_hasError) Positioned.fill(child: _buildErrorOverlay()),
              _buildSwitchDot(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWebView() {
    if (_renderGone) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.refresh, size: 42, color: Color(0xFF8C3B0E)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                setState(() {
                  _renderGone = false;
                  _hasError = false;
                  _webViewKey = UniqueKey();
                });
              },
              child: const Text('Reload'),
            ),
          ],
        ),
      );
    }

    return InAppWebView(
      key: _webViewKey,
      initialUrlRequest: URLRequest(url: WebUri(_portalUrl)),
      initialSettings: _webViewSettings,
      initialUserScripts: UnmodifiableListView<UserScript>(
        <UserScript>[
          UserScript(
            source: _guardScriptSource,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
            forMainFrameOnly: false,
          ),
        ],
      ),
      onWebViewCreated: (InAppWebViewController controller) {
        _controller = controller;
        controller.addJavaScriptHandler(
          handlerName: 'portalActivity',
          callback: (List<dynamic> args) {
            _resetInactivityTimer();
          },
        );
      },
      onLoadStop: (InAppWebViewController controller, WebUri? url) async {
        await _invoke('flushCookies');
      },
      onProgressChanged: (InAppWebViewController controller, int progress) {
        if (!mounted) {
          return;
        }
        setState(() {
          _progress = progress.toDouble();
        });
      },
      onReceivedError: (
        InAppWebViewController controller,
        WebResourceRequest request,
        WebResourceError error,
      ) {
        if (request.isForMainFrame == true && mounted) {
          setState(() {
            _hasError = true;
          });
        }
      },
      shouldOverrideUrlLoading: (
        InAppWebViewController controller,
        NavigationAction action,
      ) async {
        final WebUri? uri = action.request.url;
        if (uri == null) {
          return NavigationActionPolicy.CANCEL;
        }
        final String scheme = uri.scheme.toLowerCase();
        if (scheme == 'http' || scheme == 'https' || scheme == 'about') {
          return NavigationActionPolicy.ALLOW;
        }
        return NavigationActionPolicy.CANCEL;
      },
      onCreateWindow: (
        InAppWebViewController controller,
        CreateWindowAction action,
      ) async {
        final WebUri? uri = action.request.url;
        if (uri != null) {
          final String target = uri.toString();
          if (target.startsWith('http://') || target.startsWith('https://')) {
            try {
              await controller.loadUrl(urlRequest: URLRequest(url: uri));
            } catch (_) {}
          }
        }
        return false;
      },
      onDownloadStartRequest: (
        InAppWebViewController controller,
        DownloadStartRequest request,
      ) {
        // Download shuru nahin hone dena.
      },
      onRenderProcessGone: (
        InAppWebViewController controller,
        RenderProcessGoneDetail detail,
      ) {
        if (mounted) {
          setState(() {
            _renderGone = true;
          });
        }
      },
      onPermissionRequest: _onPermissionRequest,
    );
  }

  Widget _buildProgressBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: SizedBox(
          height: 3,
          child: LinearProgressIndicator(
            value: _progress <= 0 ? null : _progress / 100.0,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorOverlay() {
    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.wifi_off, size: 48, color: Color(0xFF8C3B0E)),
          const SizedBox(height: 12),
          const Text(
            'No internet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _retryLoad,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchDot() {
    return Positioned(
      top: _dotTopOffset,
      right: 0,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _instantExit,
        onLongPress: _openSettings,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: _dotOpacity),
                border: Border.all(
                  color: Colors.white.withValues(alpha: _dotOpacity),
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
