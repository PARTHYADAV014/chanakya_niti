import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/portal_prefs.dart';

/// Reset ke waqt service workers hatane wali chhoti script.
const String _unregisterScript =
    "try{navigator.serviceWorker&&navigator.serviceWorker.getRegistrations()"
    ".then(function(r){for(var i=0;i<r.length;i++){r[i].unregister();}});}"
    "catch(e){}";

/// Portal ki settings badalne wala parda.
///
/// PIN, auto-lock samay, sensor threshold, dot ki shakal aur alag-alag
/// trigger switches yahin se badalte hain. Yeh parda pop hote waqt
/// 'reload' ya 'reset' bhi lauta sakta hai.
class PortalSettingsScreen extends StatefulWidget {
  const PortalSettingsScreen({super.key, this.controller});

  /// Live web view controller, sirf data mitane ke waqt kaam aata hai.
  final InAppWebViewController? controller;

  @override
  State<PortalSettingsScreen> createState() => _PortalSettingsScreenState();
}

class _PortalSettingsScreenState extends State<PortalSettingsScreen> {
  static const MethodChannel _guard =
      MethodChannel('com.desi.chanakya_niti/system_guard');

  final TextEditingController _currentPin = TextEditingController();
  final TextEditingController _newPin = TextEditingController();

  PortalPrefs? _prefs;

  double _autoLock = PortalPrefs.defaultAutoLockSeconds.toDouble();
  double _shake = PortalPrefs.defaultShakeThreshold;
  double _dotOpacity = PortalPrefs.defaultDotOpacity;
  double _dotOffset = PortalPrefs.defaultDotTopOffset;

  bool _flipLock = true;
  bool _volumeDouble = true;
  bool _twoFinger = true;
  bool _threeFinger = true;
  bool _focusLoss = true;
  bool _backLock = false;
  bool _clearCache = false;

  bool _busy = false;
  String? _pinNotice;
  bool _pinError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _currentPin.dispose();
    _newPin.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final SharedPreferences sp = await SharedPreferences.getInstance();
    final PortalPrefs prefs = PortalPrefs(sp);
    if (!mounted) {
      return;
    }
    setState(() {
      _prefs = prefs;
      _autoLock = prefs.autoLockSeconds.toDouble();
      _shake = prefs.shakeThreshold;
      _dotOpacity = prefs.dotOpacity;
      _dotOffset = prefs.dotTopOffset;
      _flipLock = prefs.flipLockEnabled;
      _volumeDouble = prefs.volumeDoubleEnabled;
      _twoFinger = prefs.twoFingerEnabled;
      _threeFinger = prefs.threeFingerEnabled;
      _focusLoss = prefs.focusLossEnabled;
      _backLock = prefs.backButtonLockEnabled;
      _clearCache = prefs.clearCacheOnSwitch;
    });
  }

  Future<void> _savePin() async {
    final PortalPrefs? prefs = _prefs;
    if (prefs == null) {
      return;
    }
    final String current = _currentPin.text.trim();
    final String next = _newPin.text.trim();
    if (current != prefs.accessPin) {
      setState(() {
        _pinNotice = 'Current PIN galat hai.';
        _pinError = true;
      });
      return;
    }
    if (next.length < 4) {
      setState(() {
        _pinNotice = 'Naya PIN kam se kam 4 akshar ka hona chahiye.';
        _pinError = true;
      });
      return;
    }
    await prefs.setAccessPin(next);
    if (!mounted) {
      return;
    }
    _currentPin.clear();
    _newPin.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _pinNotice = 'PIN badal gaya.';
      _pinError = false;
    });
  }

  Future<void> _confirmReset() async {
    if (_busy) {
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Reset All Portal Data'),
          content: const Text(
            'Cookies, cache aur local storage mit jaayenge. Aage badhein?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );
    if (ok != true) {
      return;
    }
    setState(() => _busy = true);
    await _runReset();
    if (!mounted) {
      return;
    }
    Navigator.pop(context, 'reset');
  }

  Future<void> _runReset() async {
    try {
      await CookieManager.instance().deleteAllCookies();
    } catch (_) {}
    try {
      await _guard.invokeMethod<void>('flushCookies');
    } catch (_) {}
    try {
      await WebStorageManager.instance().deleteAllData();
    } catch (_) {}
    try {
      await InAppWebViewController.clearAllCache();
    } catch (_) {}
    try {
      await widget.controller?.evaluateJavascript(source: _unregisterScript);
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Portal Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: <Widget>[
          _sectionTitle('Access PIN'),
          _buildPinSection(),
          const Divider(height: 32),
          _sectionTitle('Auto-Lock Timeout'),
          _buildSlider(
            value: _autoLock,
            min: PortalPrefs.minAutoLockSeconds.toDouble(),
            max: PortalPrefs.maxAutoLockSeconds.toDouble(),
            divisions: 117,
            label: '${_autoLock.round()} s',
            onChanged: (double v) => setState(() => _autoLock = v),
            onChangeEnd: (double v) => _prefs?.setAutoLockSeconds(v.round()),
          ),
          const Divider(height: 32),
          _sectionTitle('Shake Sensitivity'),
          _buildSlider(
            value: _shake,
            min: PortalPrefs.minShakeThreshold,
            max: PortalPrefs.maxShakeThreshold,
            divisions: 35,
            label: '${_shake.toStringAsFixed(1)} m/s²',
            onChanged: (double v) => setState(() => _shake = v),
            onChangeEnd: (double v) => _prefs?.setShakeThreshold(v),
          ),
          const Divider(height: 32),
          _sectionTitle('Dot Appearance'),
          _buildSlider(
            value: _dotOpacity,
            min: PortalPrefs.minDotOpacity,
            max: PortalPrefs.maxDotOpacity,
            divisions: 16,
            label: 'Opacity ${_dotOpacity.toStringAsFixed(2)}',
            onChanged: (double v) => setState(() => _dotOpacity = v),
            onChangeEnd: (double v) => _prefs?.setDotOpacity(v),
          ),
          const SizedBox(height: 4),
          _buildSlider(
            value: _dotOffset,
            min: PortalPrefs.minDotTopOffset,
            max: PortalPrefs.maxDotTopOffset,
            divisions: 32,
            label: 'Top ${_dotOffset.round()} px',
            onChanged: (double v) => setState(() => _dotOffset = v),
            onChangeEnd: (double v) => _prefs?.setDotTopOffset(v),
          ),
          const Divider(height: 32),
          _sectionTitle('Quick-Switch Triggers'),
          _buildToggle(
            title: 'Face-Down Flip Lock',
            value: _flipLock,
            onChanged: (bool v) {
              setState(() => _flipLock = v);
              _prefs?.setFlipLockEnabled(v);
            },
          ),
          _buildToggle(
            title: 'Double-Press Volume Down Lock',
            value: _volumeDouble,
            onChanged: (bool v) {
              setState(() => _volumeDouble = v);
              _prefs?.setVolumeDoubleEnabled(v);
            },
          ),
          _buildToggle(
            title: 'Two-Finger Swipe Lock',
            value: _twoFinger,
            onChanged: (bool v) {
              setState(() => _twoFinger = v);
              _prefs?.setTwoFingerEnabled(v);
            },
          ),
          _buildToggle(
            title: 'Three-Finger Tap Lock',
            value: _threeFinger,
            onChanged: (bool v) {
              setState(() => _threeFinger = v);
              _prefs?.setThreeFingerEnabled(v);
            },
          ),
          _buildToggle(
            title: 'Notification Shade / Focus-Loss Lock',
            value: _focusLoss,
            onChanged: (bool v) {
              setState(() => _focusLoss = v);
              _prefs?.setFocusLossEnabled(v);
            },
          ),
          _buildToggle(
            title: 'System Back Button Lock',
            value: _backLock,
            onChanged: (bool v) {
              setState(() => _backLock = v);
              _prefs?.setBackButtonLockEnabled(v);
            },
          ),
          _buildToggle(
            title: 'Clear media cache on quick-switch',
            value: _clearCache,
            onChanged: (bool v) {
              setState(() => _clearCache = v);
              _prefs?.setClearCacheOnSwitch(v);
            },
          ),
          const Divider(height: 32),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.pop(context, 'reload'),
            icon: const Icon(Icons.refresh),
            label: const Text('Reload Portal Page'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _confirmReset,
            icon: const Icon(Icons.delete_forever),
            label: const Text('Reset All Portal Data'),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Color(0xFF8C3B0E),
        ),
      ),
    );
  }

  Widget _buildPinSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _currentPin,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Current PIN',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _newPin,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'New PIN (min 4 characters)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _savePin,
          child: const Text('Save New PIN'),
        ),
        if (_pinNotice != null) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            _pinNotice!,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: _pinError
                  ? const Color(0xFFC62828)
                  : const Color(0xFF2E7D32),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSlider({
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String label,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          label: label,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ],
    );
  }

  Widget _buildToggle({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      value: value,
      onChanged: onChanged,
    );
  }
}
