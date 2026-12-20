# PeerUp network backend

The backend is hosted on this Mac at `http://Kemal-MacBook-Air.local:8787` (current IP: `10.208.0.73`). It listens on all interfaces and requires Clerk sessions for private endpoints. The app now uses the local hostname, which works on an iPhone on the same network.

Run **Start Network Backend.command** to start/restart this project's server for the LAN. Keep the Mac awake. Allow incoming connections for Python if macOS prompts. Guest Wi-Fi/client isolation or firewall rules may prevent another device from connecting.

Check `http://10.208.0.73:8787/health` from another device. This is LAN HTTP, not a public Internet HTTPS server; do not expose this port through the router.

Railway is connected but rejected project creation: “Your trial has expired. Please select a plan to continue using Railway.” Global deployment remains pending a Railway plan. The deployment source snapshot, persistent-volume entrypoint and URL verification script are ready in Deployment/. Once deployed, Deployment/set_api_url.py verifies the HTTPS health/auth instance before updating the app.

A fresh Railway deployment starts an empty database; it does not upload this Mac's private accounts/messages. Local and cloud data are separate unless you explicitly arrange a migration. The backend's API can be globally hosted; the current same-LAN voice/video transport still requires separate Internet media infrastructure.
