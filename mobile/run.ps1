# run.ps1 — Start the Flutter app.
# Usage: .\run.ps1 [extra flutter run args, e.g. -d <deviceId>]
#
# The backend URL comes from mobile/.env (API_BASE_URL), which points at the
# deployed Railway service. There is no adb reverse tunnel and no LAN IP
# detection any more — debug runs hit the same backend testers do.
# Override for a one-off with:
#   .\run.ps1 --dart-define="API_BASE_URL=https://other-host"

flutter run @args
