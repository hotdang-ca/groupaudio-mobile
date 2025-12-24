import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

typedef OnStateUpdate = void Function(bool isLive, bool hostConnected);
typedef OnMuteCommand = void Function(bool muted);
typedef OnKick = void Function(String reason);
typedef OnConnect = void Function();

class SignalingService {
  late IO.Socket socket;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  String? _socketId;

  OnStateUpdate? onStateUpdate;
  OnMuteCommand? onMuteCommand;
  OnKick? onKick;
  OnConnect? onConnect; // Socket connected

  void init(String url) {
    socket = IO.io(url, <String, dynamic>{
      'transports': ['websocket', 'polling'],
      'autoConnect': false,
    });

    socket.onConnect((_) {
      print('Connected to socket server');
      _socketId = socket.id;
      if (onConnect != null) onConnect!();
    });

    socket.on('state-update', (data) {
      if (onStateUpdate != null) {
        onStateUpdate!(data['isLive'], data['hostConnected']);
      }
    });

    socket.on('answer', (data) async {
      if (_peerConnection != null) {
        Map<String, dynamic> answerMap = data['answer'];
        var answer = RTCSessionDescription(answerMap['sdp'], answerMap['type']);
        await _peerConnection!.setRemoteDescription(answer);
      }
    });

    socket.on('ice-candidate', (data) async {
      if (_peerConnection != null) {
        Map<String, dynamic> candidateMap = data['candidate'];
        var candidate = RTCIceCandidate(
          candidateMap['candidate'],
          candidateMap['sdpMid'],
          candidateMap['sdpMLineIndex'],
        );
        await _peerConnection!.addCandidate(candidate);
      }
    });

    socket.on('mute-command', (data) {
      print("Mute command received: ${data['muted']}");
      bool muted = data['muted'];
      if (onMuteCommand != null) onMuteCommand!(muted);
      _localStream?.getAudioTracks().forEach((track) {
        track.enabled = !muted;
      });
    });

    socket.on('force-disconnect', (data) {
      if (onKick != null) onKick!(data['reason'] ?? 'unknown');
      hangUp();
    });

    // socket.connect(); // Removed auto-connect
  }

  void connect() {
    socket.connect();
  }

  void register(String name) {
    socket.emit('register-client', {'name': name});
  }

  Future<void> dialIn() async {
    final config = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
    };

    _peerConnection = await createPeerConnection(config);

    _localStream = await navigator.mediaDevices.getUserMedia({'audio': true});

    // Default to muted until host unmutes
    _localStream!.getAudioTracks().forEach((track) => track.enabled = false);

    _localStream!.getTracks().forEach((track) {
      _peerConnection!.addTrack(track, _localStream!);
    });

    _peerConnection!.onIceCandidate = (candidate) {
      socket.emit('ice-candidate', {
        'target': 'host',
        'candidate': {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        },
      });
    };

    RTCSessionDescription offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    socket.emit('dial-in', {
      'offer': {'sdp': offer.sdp, 'type': offer.type},
    });
  }

  void hangUp() {
    _localStream?.getTracks().forEach((track) => track.stop());
    _peerConnection?.close();
    _peerConnection = null;
    socket.emit('client-hangup');
  }

  void dispose() {
    _localStream?.dispose();
    _peerConnection?.close();
    socket.dispose();
  }
}
