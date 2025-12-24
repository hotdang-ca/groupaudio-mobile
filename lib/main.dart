import 'dart:async';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'signaling_service.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WebRTC Client',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF111827),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SignalingService _signaling = SignalingService();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController(
    text: "http://10.0.2.2:3000",
  ); // Default for Emulator

  bool _isRegistered = false;
  bool _hostLive = false;
  bool _hostConnected = false;
  String _status = "idle"; // idle, dialing, connected
  bool _mutedByHost = true;
  int _cooldown = 0;
  Timer? _cooldownTimer;
  bool _isConnecting = false;
  bool _socketInitialized = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _requestPermissions();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('client_name');
    final url = prefs.getString('server_url');

    if (name != null) _nameController.text = name;
    if (url != null) {
      _urlController.text = url;
      _connect(url);
    }
  }

  void _connect(String url) {
    if (_socketInitialized) return; // Prevent multiple inits

    setState(() => _isConnecting = true);

    // Initialize signaling
    _signaling.init(url);
    _socketInitialized = true;

    _signaling.onStateUpdate = (isLive, hostConnected) {
      setState(() {
        _hostLive = isLive;
        _hostConnected = hostConnected;
        _isConnecting = false;
      });
    };

    _signaling.onMuteCommand = (muted) {
      setState(() {
        _mutedByHost = muted;
      });
    };

    _signaling.onKick = (reason) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("You were disconnected: $reason"),
          backgroundColor: Colors.red,
        ),
      );
      _startCooldown();
      setState(() {
        _status = "idle";
        _mutedByHost = true;
      });
    };

    _signaling.onConnect = () {
      print("Socket connected in UI");
      setState(() => _isConnecting = false);
      if (_nameController.text.isNotEmpty) {
        _signaling.register(_nameController.text);
        setState(() {
          _isRegistered = true;
        });
      }
    };

    _signaling.connect();
  }

  void _startCooldown() {
    setState(() => _cooldown = 30);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldown > 0) {
        setState(() => _cooldown--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _requestPermissions() async {
    await Permission.microphone.request();
  }

  Future<void> _enterPlatform() async {
    if (_nameController.text.isEmpty || _urlController.text.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('client_name', _nameController.text);
    await prefs.setString('server_url', _urlController.text);

    if (!_socketInitialized) {
      _connect(_urlController.text);
    } else {
      // If we switched URLs, we might need to handle that,
      // but for now let's assume simple flow.
      // If already init, just register.
      _signaling.register(_nameController.text);
      setState(() => _isRegistered = true);
    }
  }

  void _dialIn() {
    setState(() {
      _status = "dialing";
    });
    _signaling
        .dialIn()
        .then((_) {
          setState(() {
            _status = "connected";
          });
        })
        .catchError((e) {
          print("Error dialing in: $e");
          setState(() {
            _status = "idle";
          });
        });
  }

  void _hangUp() {
    _signaling.hangUp();
    setState(() {
      _status = "idle";
      _mutedByHost = true;
    });
  }

  @override
  void dispose() {
    _signaling.dispose();
    _nameController.dispose();
    _urlController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isRegistered ? _nameController.text : "Join Audio Platform",
        ),
        backgroundColor: const Color(0xFF1F2937),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16.0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _hostLive ? Colors.green : Colors.grey,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _hostLive ? "LIVE" : "OFFLINE",
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Padding(padding: const EdgeInsets.all(20.0), child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (!_isRegistered) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextField(
            controller: _urlController,
            decoration: const InputDecoration(
              filled: true,
              fillColor: Color(0xFF374151),
              hintText: "Server URL (e.g. http://10.0.2.2:3000)",
              labelText: "Server URL",
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              filled: true,
              fillColor: Color(0xFF374151),
              hintText: "Enter your name",
              labelText: "Display Name",
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: _enterPlatform,
              child: _isConnecting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      "ENTER",
                      style: TextStyle(fontSize: 18, color: Colors.white),
                    ),
            ),
          ),
        ],
      );
    }

    if (_status == "connected") {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _mutedByHost
                    ? Colors.red.withOpacity(0.2)
                    : Colors.green.withOpacity(0.2),
                boxShadow: [
                  if (!_mutedByHost)
                    BoxShadow(
                      color: Colors.green.withOpacity(0.5),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                ],
              ),
              child: Center(
                child: Text(
                  _mutedByHost ? "🔇" : "🎙️",
                  style: const TextStyle(fontSize: 64),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Text(
              _mutedByHost ? "YOU ARE MUTED" : "YOU ARE LIVE",
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _mutedByHost ? "Wait for the host to unmute you" : "Speak now!",
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: 200,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade900,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _hangUp,
                child: const Text(
                  "HANG UP",
                  style: TextStyle(fontSize: 16, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            _cooldown > 0
                ? "Wait $_cooldown seconds..."
                : _hostLive
                ? "The line is open."
                : "Waiting for host...",
            style: TextStyle(
              fontSize: 18,
              color: _cooldown > 0 ? Colors.red : Colors.grey,
            ),
          ),
          const SizedBox(height: 32),
          _status == "dialing"
              ? const CircularProgressIndicator()
              : SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _hostLive && _cooldown == 0
                          ? Colors.green
                          : Colors.grey[800],
                      padding: const EdgeInsets.symmetric(vertical: 20),
                    ),
                    onPressed: (_hostLive && _cooldown == 0) ? _dialIn : null,
                    child: Text(
                      _cooldown > 0 ? "COOLDOWN ($_cooldown)" : "📞 DIAL IN",
                      style: const TextStyle(fontSize: 20, color: Colors.white),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}
