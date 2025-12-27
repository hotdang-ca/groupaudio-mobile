# Ionized Crater: Mobile Client

A Flutter-based client for the Ionized Crater WebRTC platform. Allows users to connect to a Host session, dial in, and participate in audio calls.

## Prerequisites

*   Flutter SDK
*   Android Studio / Xcode (for emulators or device building)

## Getting Started

1.  **Install Dependencies**:
    ```bash
    flutter pub get
    ```

2.  **Run Application**:
    ```bash
    flutter run
    ```

## Configuration

On the first screen, you will be asked for:

1.  **Server URL**: The address of your Signaling Server (the Next.js app).
    *   **Android Emulator**: `http://10.0.2.2:3000` (Default)
    *   **iOS Simulator**: `http://localhost:3000`
    *   **Real Device**: Use your machine's LAN IP (e.g., `http://192.168.1.5:3000`) or an `ngrok` HTTPS URL (e.g., `https://xyz.ngrok-free.app`).
2.  **Display Name**: Your name as seen by the Host.

## Troubleshooting

*   **Microphone Permissions**: The app should request permissions on launch. If audio fails, check your device settings.
*   **Connection Failed**: Ensure the Server URL is reachable from your mobile device. If using `localhost` on a real device, it won't work; use LAN IP or ngrok.
