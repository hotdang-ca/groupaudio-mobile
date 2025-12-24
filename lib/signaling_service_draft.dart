import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

typedef OnStateUpdate = void Function(bool isLive, bool hostConnected);
typedef OnMuteCommand = void Function(bool muted);
typedef OnConnect = void Function();

class SignalingService {
  late IO.Socket socket;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  String? _socketId;
  
  OnStateUpdate? onStateUpdate;
  OnMuteCommand? onMuteCommand;
  OnConnect? onConnect;

  void init(String url) {
    socket = IO.io(url, <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
    });

    socket.onConnect((_) {
      print('Connected to socket server');
      _socketId = socket.id;
    });

    socket.on('state-update', (data) {
      if (onStateUpdate != null) {
        onStateUpdate!(data['isLive'], data['hostConnected']);
      }
    });

    socket.on('answer', (data) async {
       if (_peerConnection != null) {
         var answer = RTCSessionDescription(data['answer']['sdp'], data['answer']['type']);
         await _peerConnection!.setRemoteDescription(answer);
       }
    });
    
    socket.on('ice-candidate', (data) async {
        if (_peerConnection != null) {
            var candidate = RTCIceCandidate(
                data['candidate']['candidate'],
                data['candidate']['sdpMid'],
                data['candidate']['sdpMLineIndex']
            );
            await _peerConnection!.addCandidate(candidate);
        }
    });

    socket.on('mute-command', (data) {
      bool muted = data['muted'];
      if(onMuteCommand != null) onMuteCommand!(muted);
      _localStream?.getAudioTracks().forEach((track) {
         track.enabled = !muted;
      });
    });

    socket.connect();
  }

  void register(String name) {
    socket.emit('register-client', {'name': name});
  }

  Future<void> dialIn() async {
    final config = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ]
    };

    _peerConnection = await createPeerConnection(config);
    
    _localStream = await navigator.mediaDevices.getUserMedia({'audio': true});
    // Start muted effectively until host unmutes? 
    // Requirement says host unmutes.
    _localStream!.getAudioTracks().forEach((track) => track.enabled = false);

    _localStream!.getTracks().forEach((track) {
      _peerConnection!.addTrack(track, _localStream!);
    });

    _peerConnection!.onIceCandidate = (candidate) {
       // Ideally we send candidates only after signaling, but simple-peer might handle early candidates or we can buffer.
       // However, we set trickle: false on simple-peer, so it might expect full SDP?
       // Actually I set trickle:false in simple-peer options. But wait, if initiator (Flutter) sends offer, simple-peer (Host) answers.
       // If flutter sends trickle candidates, simple-peer receives them and calls `.signal(candidate)`.
       // So sending them is fine.
       socket.emit('ice-candidate', {
           'target': 'host', // The server logic routes based on current host socket ID if we emit to a specific target? 
           // Wait, server expects 'target' ID. Client doesn't know Host ID unless it's in state.
           // Checked server code:
           // socket.on('ice-candidate', ({ target, candidate }) => { io.to(target).emit(...) })
           // Client needs Host ID.
       });
       // Actually, the server doesn't send "Host ID" explicitly to client in state.
       // State has { hostConnected: bool }.
       // We should update server to handle "target: host" or send host ID.
       // OR, just modify server code to lookup host.
       // For now, let's assume I fix server to handle 'dial-in' which implies target is host.
       // But 'ice-candidate' is generic.
       // I'll update server logic to handle target='host' or simpler: client just emits 'client-candidate'?
       // Let's stick to modifying server to facilitate this or exposing Host ID.
       // I'll expose Host ID in `state-update`.
    };

    // Correct approach for sending candidates:
    // We need host ID.
    // I will read hostId from state-update.
  }
  
  // Revised approach:
  // 1. Get Host ID from state.
  String? hostId;
  
  // Update state listener:
  // socket.on('state-update', (data) { hostId = data['hostSocketId']; ... })
  
  // Implementation continued in file content...
}
