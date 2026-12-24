# Masar — Smart Registration Advisor

This is the complete Flutter and FastAPI hackathon implementation.

## Quick start (Windows)

1. Clone this private repository.
2. Install Python 3.11/3.12, Node.js 20+ and Flutter SDK (add Flutter to PATH).
3. Double-click `START_MASAR.bat`. It installs dependencies, clean-builds the current Flutter website and starts the backend. Enter your private n8n Header Auth key once when prompted.
4. Open http://127.0.0.1:8000/masar-start and sign in or create an account.
5. Run `TEST_MASAR.bat` to test the live Firebase/n8n connection.

See [RUN_MASAR.md](RUN_MASAR.md) for configuration and [TEST_RESULTS.md](TEST_RESULTS.md) for verified test results. Keep `backend/.env` private. The project retains the original Android/iOS/desktop platform scaffolding. Native app builds require additional device-network configuration.
