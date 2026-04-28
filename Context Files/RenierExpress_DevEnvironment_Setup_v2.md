# Renier Express — Development Environment Setup Guide

**For:** Cayetano, Espoltero, Fontanilla, Taduran  
**Date:** April 22, 2026  
**Goal:** Every team member runs the exact same development environment, can push code, and see changes reflected on everyone else's machine.

---

## 0. WHAT EACH PERSON NEEDS INSTALLED BEFORE ANYTHING ELSE

Every team member installs these on their own machine. These are prerequisites. Do not skip any.

### 0.1 Required Software

| Tool | Version | Why | Install |
|------|---------|-----|---------|
| Git | Latest | Version control | https://git-scm.com/downloads |
| Node.js | 20 LTS | NestJS runtime | https://nodejs.org (choose LTS) |
| npm | Comes with Node | Package manager | Installed with Node.js |
| Python | 3.11+ | DBSCAN, OR-Tools | https://www.python.org/downloads/ |
| pip | Comes with Python | Python package manager | Installed with Python |
| Flutter | 3.x stable | Mobile app | https://docs.flutter.dev/get-started/install |
| Android Studio | Latest | Android SDK, emulator | https://developer.android.com/studio |
| VS Code | Latest | Code editor | https://code.visualstudio.com |
| Docker Desktop | Latest | Local containerized testing | https://www.docker.com/products/docker-desktop |

### 0.2 VS Code Extensions (everyone installs the same set)

Open VS Code, press `Ctrl+Shift+X`, and install:

- **Dart** (Dart-Code.dart-code)
- **Flutter** (Dart-Code.flutter)
- **ESLint** (dbaeumer.vscode-eslint)
- **Prettier** (esbenp.prettier-vscode)
- **Python** (ms-python.python)
- **GitLens** (eamodio.gitlens)
- **REST Client** (humao.rest-client) — for testing API endpoints
- **Thunder Client** (rangav.vscode-thunder-client) — alternative API testing

### 0.3 Verify Installations

Every team member runs these commands and confirms the output. If any fails, fix it before proceeding.

```bash
# Check Node
node --version
# Expected: v20.x.x

# Check npm
npm --version
# Expected: 10.x.x

# Check Python
python3 --version   # macOS/Linux
python --version    # Windows
# Expected: Python 3.11.x or higher

# Check pip
pip3 --version      # macOS/Linux
pip --version       # Windows

# Check Flutter
flutter doctor
# Expected: No red X marks. Yellow warnings about Chrome/web are OK (we do not use web).

# Check Git
git --version

# Check Docker
docker --version
docker compose version
```

### 0.4 Windows-Specific Notes

- Install Python from python.org, NOT the Microsoft Store version. During installation, check "Add Python to PATH".
- For `python3` command not found on Windows: use `python` instead. Or create an alias.
- If you use PowerShell, some Unix commands (like `cat`, `export`) will not work. Use Git Bash terminal instead of PowerShell for running project scripts.
- Flutter on Windows requires the Android SDK command-line tools. Run `flutter doctor` and follow its instructions.

### 0.5 macOS-Specific Notes

- Install Python via Homebrew: `brew install python@3.11`
- For iOS development (optional, not required for defense): install Xcode from the App Store and run `sudo xcode-select --install`.

---

## 1. REPOSITORY STRUCTURE

The project uses a monorepo. One GitHub repository contains both the NestJS backend and the Flutter app, plus the Python scripts. This means everyone clones one repo and has everything.

```
renier-express/
├── backend/                          # NestJS application
│   ├── src/
│   │   ├── main.ts
│   │   ├── app.module.ts
│   │   └── modules/
│   │       ├── auth/
│   │       ├── booking/
│   │       ├── batch/
│   │       ├── route/
│   │       ├── status/
│   │       ├── pod/
│   │       ├── notification/
│   │       ├── gps/
│   │       ├── upload/
│   │       ├── rider/
│   │       ├── analytics/
│   │       ├── ai/
│   │       └── config/
│   ├── python/                       # Python scripts (DBSCAN, OR-Tools, Prophet, XGBoost)
│   │   ├── requirements.txt
│   │   ├── cluster.py
│   │   ├── optimize.py
│   │   ├── forecast.py                  # Prophet demand forecasting: train + predict
│   │   ├── estimate.py                  # XGBoost delivery time estimation: train + predict
│   │   ├── models/                      # Serialized model files (joblib)
│   │   └── utils/
│   ├── test/
│   ├── package.json
│   ├── tsconfig.json
│   ├── nest-cli.json
│   ├── Dockerfile                    # For Railway deployment
│   ├── .env.example                  # Template (never commit real .env)
│   └── .eslintrc.js
├── mobile/                           # Flutter application
│   ├── lib/
│   │   ├── main.dart
│   │   ├── app.dart
│   │   ├── config/
│   │   ├── models/
│   │   ├── services/
│   │   ├── providers/
│   │   ├── screens/
│   │   ├── widgets/
│   │   └── utils/
│   ├── android/
│   ├── ios/
│   ├── pubspec.yaml
│   ├── analysis_options.yaml
│   └── .env.example
├── docs/                             # Documentation
│   ├── technical-spec.md
│   ├── api-contracts.md
│   └── setup-guide.md
├── .gitignore
├── .editorconfig                     # Consistent formatting across machines
├── README.md
└── docker-compose.dev.yml            # Local development services (optional)
```

---

## 2. INITIAL SETUP (ONE PERSON DOES THIS ONCE)

Justinn (or whoever is designated as the repo owner) does these steps once. Everyone else clones afterward.

### 2.1 Create the GitHub Repository

1. Go to github.com and create a new repository: `renier-express` (private).
2. Add all 3 team members as collaborators: Settings > Collaborators > Add people.
3. Set branch protection on `main`: Settings > Branches > Add rule for `main`:
   - Check "Require a pull request before merging"
   - Check "Require approvals" (set to 1)
   - This prevents anyone from pushing directly to main. All changes go through PRs.

### 2.2 Initialize the Repository Locally

```bash
# Create the project directory
mkdir renier-express
cd renier-express

# Initialize git
git init
git branch -M main
```

### 2.3 Create the NestJS Backend

```bash
# Install NestJS CLI globally
npm install -g @nestjs/cli

# Create the NestJS project inside the backend/ directory
nest new backend --package-manager npm --skip-git

# Navigate into the backend
cd backend

# Install core dependencies
npm install @nestjs/config @nestjs/swagger @nestjs/websockets @nestjs/platform-socket.io
npm install @supabase/supabase-js
npm install firebase-admin
npm install class-validator class-transformer
npm install helmet
npm install --save-dev @types/multer

# Create the Python virtual environment and install dependencies
cd python
# Create requirements.txt first (see below)
python3 -m venv venv
source venv/bin/activate        # macOS/Linux
# OR: venv\Scripts\activate     # Windows
pip install -r requirements.txt
deactivate

cd ../..  # Back to repo root
```

**Create `backend/python/requirements.txt`:**
```
scikit-learn==1.5.2
ortools==9.11.4210
numpy==1.26.4
prophet==1.1.6
xgboost==2.1.3
pandas==2.2.3
joblib==1.4.2
```

### 2.4 Create the Flutter App

```bash
# From repo root
flutter create mobile --org com.renierexpress --project-name renier_express

cd mobile

# Install core dependencies (add to pubspec.yaml, then run flutter pub get)
flutter pub add supabase_flutter
flutter pub add dio
flutter pub add flutter_riverpod
flutter pub add google_maps_flutter
flutter pub add geolocator
flutter pub add image_picker
flutter pub add hive
flutter pub add hive_flutter
flutter pub add firebase_core
flutter pub add firebase_messaging
flutter pub add hand_signature
flutter pub add go_router
flutter pub add intl
flutter pub add cached_network_image
flutter pub add flutter_dotenv

# Dev dependencies
flutter pub add --dev build_runner
flutter pub add --dev hive_generator

cd ..  # Back to repo root
```

### 2.5 Create the .gitignore

**Create `.gitignore` at the repo root:**
```gitignore
# ============ GENERAL ============
.DS_Store
Thumbs.db
*.log
.env
.env.local
.env.production

# ============ NODE / NESTJS ============
backend/node_modules/
backend/dist/
backend/.env
backend/coverage/

# ============ PYTHON ============
backend/python/venv/
backend/python/__pycache__/
backend/python/*.pyc
backend/python/models/*.pkl
backend/python/models/*.json
*.egg-info/

# ============ FLUTTER ============
mobile/.dart_tool/
mobile/.packages
mobile/.pub-cache/
mobile/.pub/
mobile/build/
mobile/.flutter-plugins
mobile/.flutter-plugins-dependencies
mobile/.env

# ============ ANDROID ============
mobile/android/.gradle/
mobile/android/app/debug/
mobile/android/app/profile/
mobile/android/app/release/
mobile/android/local.properties
mobile/android/key.properties
mobile/android/app/google-services.json

# ============ IOS ============
mobile/ios/Pods/
mobile/ios/.symlinks/
mobile/ios/Flutter/Flutter.framework
mobile/ios/Flutter/Flutter.podspec
mobile/ios/Runner/GoogleService-Info.plist

# ============ IDE ============
.idea/
.vscode/settings.json
*.iml
```

### 2.6 Create the .editorconfig

**Create `.editorconfig` at the repo root (ensures consistent formatting across all machines):**
```ini
root = true

[*]
indent_style = space
indent_size = 2
end_of_line = lf
charset = utf-8
trim_trailing_whitespace = true
insert_final_newline = true

[*.py]
indent_size = 4

[*.md]
trim_trailing_whitespace = false
```

### 2.7 Create Environment File Templates

**Create `backend/.env.example`:**
```bash
# Supabase
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your-anon-key
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key

# Google Maps
GOOGLE_MAPS_API_KEY=your-google-maps-api-key

# Firebase
FIREBASE_PROJECT_ID=your-firebase-project-id
FIREBASE_CLIENT_EMAIL=your-firebase-client-email
FIREBASE_PRIVATE_KEY="your-firebase-private-key"

# Supabase Storage
SUPABASE_STORAGE_DCPH_BUCKET=dcph-ids
SUPABASE_STORAGE_ITEM_BUCKET=item-photos
SUPABASE_STORAGE_POD_BUCKET=pod-photos
SUPABASE_STORAGE_SIGNATURE_BUCKET=signatures
SUPABASE_STORAGE_SIGNED_URL_TTL_SECONDS=3600

# App
PORT=3000
NODE_ENV=development
PYTHON_PATH=python3

# Hub Coordinates
BULACAN_HUB_LAT=14.7960
BULACAN_HUB_LNG=121.0437
MAKATI_HUB_LAT=14.5547
MAKATI_HUB_LNG=121.0244
```

**Create `mobile/.env.example`:**
```bash
API_BASE_URL=http://10.0.2.2:3000
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your-anon-key
GOOGLE_MAPS_KEY=your-google-maps-key
```

### 2.8 Push the Initial Commit

```bash
git add .
git commit -m "feat: initial project structure with NestJS backend and Flutter mobile app"
git remote add origin https://github.com/your-username/renier-express.git
git push -u origin main
```

---

## 3. WHAT EVERY OTHER TEAM MEMBER DOES (CLONE AND SETUP)

After Justinn pushes the initial repo, the other 3 team members do the following:

### 3.1 Clone the Repository

```bash
git clone https://github.com/your-username/renier-express.git
cd renier-express
```

### 3.2 Setup the Backend

```bash
cd backend

# Install Node dependencies
npm install

# Setup Python virtual environment
cd python
python3 -m venv venv
source venv/bin/activate        # macOS/Linux
# OR: venv\Scripts\activate     # Windows
pip install -r requirements.txt
deactivate

cd ..

# Create your local .env file from the template
cp .env.example .env
# THEN: Edit .env and fill in the real values (Justinn provides these via secure channel)

cd ..
```

### 3.3 Setup the Mobile App

```bash
cd mobile

# Get Flutter dependencies
flutter pub get

# Create your local .env file
cp .env.example .env
# THEN: Edit .env and fill in the real values

cd ..
```

### 3.4 Verify Everything Runs

```bash
# Terminal 1: Start the NestJS backend
cd backend
npm run start:dev
# Expected: "Nest application successfully started" on port 3000

# Terminal 2: Start the Flutter app
cd mobile
flutter run
# Expected: App launches on connected device or emulator
```

---

## 4. SHARED SERVICES SETUP (ONE PERSON DOES THIS ONCE, EVERYONE USES THE SAME CREDENTIALS)

These are the external services. One person (Justinn) creates the accounts and shares the credentials with the team via a secure channel (not in the repo, not in a group chat). Use a shared password manager or an encrypted note.

### 4.1 Supabase Project

1. Go to https://supabase.com and create an account.
2. Create a new project. Name: `renier-express`. Region: closest to Philippines (Singapore).
3. Wait for the project to provision.
4. Go to Settings > API. Copy:
   - Project URL (this is `SUPABASE_URL`)
   - `anon` public key (this is `SUPABASE_ANON_KEY`)
   - `service_role` secret key (this is `SUPABASE_SERVICE_ROLE_KEY`)
5. Go to SQL Editor. Paste and run the full schema from Section 3.1 of the Technical Specification.
6. Enable RLS on all tables.
7. Create the RLS policies.
8. Go to Authentication > Providers > Enable Email provider. Disable "Confirm email" (your admin approval replaces email confirmation).
9. Open Storage and create these buckets: `dcph-ids`, `item-photos`, `pod-photos`, `signatures`. Set `dcph-ids`, `pod-photos`, and `signatures` as private buckets.
10. Upgrade the project to the Pro tier before the team starts storing production-like images so the project includes the required 100 GB storage allocation.

**Everyone uses the SAME Supabase project.** There is one shared database for the entire team during development. This is intentional. You want to see each other's test data. If someone creates a test booking, it should appear in the admin screen on another person's device.

### 4.2 Firebase Project

1. Go to https://console.firebase.google.com and create a new project: `renier-express`.
2. Add an Android app: package name `com.renierexpress.renier_express`.
3. Download `google-services.json`. Place it in `mobile/android/app/`.
4. Go to Project Settings > Service accounts > Generate new private key. Download the JSON file. Extract `project_id`, `client_email`, and `private_key` for the backend `.env`.
5. Enable Cloud Messaging in the Firebase console.

**`google-services.json` goes in the repo** (it is not secret, it contains public identifiers). Add it to `mobile/android/app/` and commit it.

### 4.3 Google Maps Platform

1. Go to https://console.cloud.google.com.
2. Create a project or use the Firebase project (they can share a GCP project).
3. Enable: Geocoding API, Places API (New), Routes API, Maps SDK for Android, Maps SDK for iOS.
4. Create an API key. For development, leave it unrestricted. Before defense, restrict to your app's package name.
5. Share the API key. This goes in both `backend/.env` and `mobile/.env`.

### 4.4 Supabase Storage

1. Open the same Supabase project used for database, auth, and realtime.
2. Upgrade the project to the Pro tier so the team has the required 100 GB storage allocation.
3. Create these buckets: `dcph-ids`, `item-photos`, `pod-photos`, `signatures`.
4. Set `dcph-ids`, `pod-photos`, and `signatures` as private buckets. Keep `item-photos` private by default.
5. No extra third-party storage credentials are needed. The backend uses the existing `SUPABASE_SERVICE_ROLE_KEY` to upload files and generate signed URLs.

### 4.5 Railway (for deployment only, not needed for local dev)

1. Go to https://railway.com and create an account.
2. Connect the GitHub repo.
3. Create a new service from the repo, pointing to the `backend/` directory.
4. Add all backend environment variables.
5. Railway auto-deploys on push to `main`.

**During development, you do NOT use Railway.** Everyone runs the backend locally. Railway is only for the deployed version that the defense demo uses.

---

## 5. HOW THE SHARED ENVIRONMENT ACTUALLY WORKS

### 5.1 The Architecture During Development

```
┌─────────────────────────────┐
│ DEVELOPER'S MACHINE         │
│                             │
│  Flutter App (emulator)     │──── HTTP ──── NestJS (localhost:3000)
│                             │                │
│  Android Emulator           │                │ Supabase JS Client
│  OR Physical Phone (WiFi)   │                │
└─────────────────────────────┘                ▼
                                    ┌──────────────────────┐
                                    │ SUPABASE CLOUD        │
                                    │ (shared by all 4 devs)│
                                    │                      │
                                    │ PostgreSQL            │
                                    │ Auth                  │
                                    │ Realtime              │
                                    └──────────────────────┘
```

Everyone runs their own NestJS backend locally, but they all connect to the SAME Supabase cloud database. This means:

- If Developer A creates a test user, Developer B can see it in the database.
- If Developer C creates a test booking, Developer D sees it in the admin screen.
- There are no local databases to set up, synchronize, or migrate independently.

The Flutter app on the emulator connects to `localhost:3000` (which is `10.0.2.2:3000` from the Android emulator's perspective).

### 5.2 The 10.0.2.2 Problem (Android Emulator)

The Android emulator runs in a virtual machine. `localhost` inside the emulator refers to the emulator itself, not your computer. To reach your computer's NestJS backend from the emulator, use the special IP `10.0.2.2`.

In `mobile/.env`:
```
API_BASE_URL=http://10.0.2.2:3000
```

If using a **physical phone** connected via USB or WiFi, use your computer's local network IP instead:
```bash
# Find your local IP
# macOS:
ifconfig | grep "inet " | grep -v 127.0.0.1
# Windows:
ipconfig
# Look for your WiFi adapter's IPv4 address, e.g., 192.168.1.105

# In mobile/.env:
API_BASE_URL=http://192.168.1.105:3000
```

**Important:** Your phone and your computer must be on the same WiFi network.

### 5.3 Running the Backend with Python Support

The NestJS backend needs to spawn Python subprocesses. This requires Python to be available in the system PATH.

**In `backend/.env`, set:**
```bash
# macOS/Linux:
PYTHON_PATH=python3

# Windows (if python3 command does not exist):
PYTHON_PATH=python

# OR use the full path to the venv Python:
PYTHON_PATH=./python/venv/bin/python3        # macOS/Linux
PYTHON_PATH=./python/venv/Scripts/python.exe  # Windows
```

**In the NestJS service that calls Python:**
```typescript
import { execFile } from 'child_process';
import { promisify } from 'util';

const execFileAsync = promisify(execFile);

async function runPythonScript(scriptName: string, inputData: any): Promise<any> {
  const pythonPath = this.configService.get<string>('PYTHON_PATH', 'python3');
  const scriptPath = path.join(__dirname, '..', '..', 'python', scriptName);
  
  // Write input to temp file
  const tmpFile = path.join(os.tmpdir(), `re-${Date.now()}.json`);
  fs.writeFileSync(tmpFile, JSON.stringify(inputData));
  
  try {
    const { stdout, stderr } = await execFileAsync(
      pythonPath,
      [scriptPath, '--input', tmpFile],
      { timeout: 30000 }  // 30 second timeout
    );
    
    if (stderr) {
      console.warn('Python stderr:', stderr);
    }
    
    return JSON.parse(stdout);
  } finally {
    fs.unlinkSync(tmpFile);  // Clean up temp file
  }
}
```

---

## 6. DAILY DEVELOPMENT WORKFLOW

### 6.1 Starting Your Work Session

Every developer, every day, before writing any code:

```bash
# 1. Pull the latest changes from main
cd renier-express
git checkout main
git pull origin main

# 2. Create a feature branch for your task
git checkout -b feature/your-task-name
# Examples:
# git checkout -b feature/booking-module
# git checkout -b feature/rider-route-screen
# git checkout -b feature/dbscan-clustering

# 3. Start the backend (Terminal 1)
cd backend
npm run start:dev

# 4. Start the Flutter app (Terminal 2)
cd mobile
flutter run
```

### 6.2 Committing and Pushing

```bash
# Stage your changes
git add .

# Commit with a descriptive message
git commit -m "feat(booking): implement create booking endpoint with geocoding"
# OR
git commit -m "fix(rider): fix route reorder not persisting to database"
# OR
git commit -m "ui(admin): add batch overview screen with map clusters"

# Push your branch
git push origin feature/your-task-name
```

### 6.3 Creating a Pull Request

1. Go to github.com/your-username/renier-express.
2. Click "Compare & pull request" for your branch.
3. Write a brief description of what you changed.
4. Assign one team member as a reviewer.
5. The reviewer checks the code (does not need to be thorough, just a quick scan for obvious issues) and approves.
6. Merge the PR into `main`.
7. Railway auto-deploys the updated `main` branch.

### 6.4 Handling Merge Conflicts

If two people edited the same file:

```bash
# On your feature branch:
git fetch origin
git merge origin/main

# If there are conflicts, Git will mark them in the files.
# Open the conflicted files, resolve the conflicts, then:
git add .
git commit -m "merge: resolve conflicts with main"
git push origin feature/your-task-name
```

**Prevention:** Communicate which files you are working on. Two people should not work on the same NestJS module or the same Flutter screen at the same time.

---

## 7. ENSURING CONSISTENCY ACROSS MACHINES

### 7.1 Node.js Version Pinning

**Create `backend/.nvmrc`:**
```
20
```

If a team member uses `nvm` (Node Version Manager), they can run `nvm use` and it will switch to Node 20. If they do not use nvm, they just need to have Node 20 installed.

### 7.2 npm Lock File

`package-lock.json` is committed to the repo. This ensures every team member installs the exact same dependency versions. Never delete it. Never run `npm install` without checking for changes to `package-lock.json`.

If you add a new dependency, commit both `package.json` AND `package-lock.json` in the same commit.

### 7.3 Flutter Version Pinning

**Create `mobile/.fvmrc`:** (if using FVM, Flutter Version Manager)
```json
{
  "flutter": "3.27.4"
}
```

If not using FVM, agree on a Flutter version and document it in the README. Everyone runs the same version. Check with `flutter --version`.

### 7.4 Python Version and Dependencies

The `requirements.txt` with pinned versions ensures everyone installs the same Python packages. The virtual environment (`venv/`) is in `.gitignore` so each person creates their own, but the packages inside are identical because they come from the same `requirements.txt`.

### 7.5 Linting and Formatting

**NestJS (backend):** ESLint + Prettier are included by default in a NestJS project. Everyone runs the same rules.

```bash
# Format all backend code
cd backend
npx prettier --write "src/**/*.ts"

# Lint all backend code
npm run lint
```

**Flutter (mobile):** The `analysis_options.yaml` enforces the same lint rules for everyone.

```bash
# Analyze all Flutter code
cd mobile
flutter analyze
```

**Rule:** Do not commit code that fails `npm run lint` or `flutter analyze`. Fix warnings before committing.

### 7.6 Editor Configuration

The `.editorconfig` file ensures:
- 2-space indentation for TypeScript, Dart, JSON, YAML
- 4-space indentation for Python
- LF line endings (not CRLF, which Windows uses by default)
- UTF-8 encoding
- Trailing whitespace trimmed

VS Code respects `.editorconfig` automatically if the EditorConfig extension is installed (it usually is by default).

**For Windows users who get CRLF issues:**
```bash
# Configure Git to convert line endings to LF on commit
git config --global core.autocrlf input
```

---

## 8. SHARED CREDENTIALS DISTRIBUTION

**Never put real credentials in the repository.** The `.env` files are in `.gitignore`.

**How to share credentials safely:**

**Option A: Shared encrypted note.** Use a tool like Notion (private page), Google Docs (restricted access), or a password manager (Bitwarden, 1Password) to store all credentials. Everyone copies from this document into their local `.env` files.

**Option B: Direct message.** Justinn sends the `.env` contents directly to each team member via a secure channel (encrypted chat, not a public group chat).

**What gets shared:**
- Supabase URL, Anon Key, Service Role Key, and shared storage bucket names
- Google Maps API Key
- Firebase credentials (project ID, client email, private key)
- Supabase Storage bucket names and signed URL TTL settings (shared as part of the backend `.env` template)

**What does NOT get shared:**
- Individual Git passwords or SSH keys (each person uses their own GitHub account)
- Personal device configurations

---

## 9. TASK ASSIGNMENT BY DEVELOPER ROLE

| Developer | Focus Area | Backend Modules | Flutter Screens | First Day Task |
|-----------|-----------|----------------|----------------|----------------|
| **A (Backend Lead)** | NestJS core, Supabase schema, auth | Auth, User, Invite, Booking, Status, Notification, Config | None (focuses on API only) | Set up Supabase schema, implement AuthModule, push API stubs |
| **B (Flutter Lead)** | Flutter architecture, Member screens | None (consumes APIs) | Login, Register, Member Home, Create Booking, Booking List, Booking Detail, Address Picker | Set up Flutter project structure, navigation, Supabase init, login screen |
| **C (Rider + GPS + POD)** | Rider experience, real-time features | GPS (WebSocket gateway), POD, Upload | Rider Home, Daily Route, Stop Detail, POD Screen, Failed Attempt, Earnings, Insertion Request | Set up rider navigation, connect to route API stub, build route list UI |
| **D (Algorithms + AI + Admin)** | Python services, AI models, admin tools | Batch, Route (Python subprocess integration), AI (Prophet + XGBoost training/inference) | Admin Home, Batch Overview, Batch Detail, Batch Edit, Rider Management, Dashboard, AI Dashboard | Write cluster.py and optimize.py, test with sample data, implement forecast.py and estimate.py with training pipelines, build admin batch and AI dashboard screens |

### Integration Handshake Points

**Day 1-2:** Developer A defines all API endpoint contracts (path, method, request/response shapes) and pushes stub endpoints that return mock data. Developers B, C, D build against these stubs.

**Day 3-4:** Developer A replaces stubs with real Supabase queries. Developers B, C, D switch from mock data to real API calls.

**Day 5-7:** Developer D's Python scripts are called by Developer A's NestJS BatchModule and RouteModule. Integration testing of the full DBSCAN + VRP pipeline. Developer D also implements forecast.py and estimate.py with training and prediction modes.

**Day 8-10:** Developer C's GPS WebSocket is connected to the backend. POD upload flow is end-to-end tested with Supabase Storage. Developer D integrates AIModule endpoints with forecast.py and estimate.py, testing cold-start fallback and model training flow.

**Day 11-12:** Full lifecycle testing. One person plays each role (Admin, Member, Rider) and walks through the entire booking-to-delivery flow.

**Day 13-14:** Bug fixes, polish, defense preparation.

---

## 10. QUICK REFERENCE COMMANDS

```bash
# ======== GIT ========
git checkout main && git pull              # Get latest
git checkout -b feature/name              # New branch
git add . && git commit -m "message"      # Commit
git push origin feature/name              # Push
git merge origin/main                     # Sync with main

# ======== BACKEND ========
cd backend
npm run start:dev                         # Start with hot reload
npm run build                             # Build for production
npm run lint                              # Check lint errors
npm test                                  # Run tests

# ======== PYTHON ========
cd backend/python
source venv/bin/activate                  # Activate venv (macOS/Linux)
venv\Scripts\activate                     # Activate venv (Windows)
python cluster.py --input test.json       # Test DBSCAN
python optimize.py --input test.json      # Test OR-Tools
python forecast.py --mode train --input test_bookings.json   # Train Prophet
python forecast.py --mode predict --input predict_input.json # Predict with Prophet
python estimate.py --mode train --input test_deliveries.json # Train XGBoost
python estimate.py --mode predict --input predict_input.json # Predict with XGBoost
deactivate                                # Leave venv

# ======== FLUTTER ========
cd mobile
flutter pub get                           # Install dependencies
flutter run                               # Run on connected device/emulator
flutter run -d chrome                     # DO NOT USE (no web frontend)
flutter analyze                           # Check lint
flutter build apk                         # Build Android APK

# ======== DOCKER (for Railway deployment testing) ========
cd backend
docker build -t renier-express-api .
docker run -p 3000:3000 --env-file .env renier-express-api
```

---

## 11. TROUBLESHOOTING COMMON ISSUES

| Problem | Cause | Fix |
|---------|-------|-----|
| `flutter run` shows "No devices" | No emulator running or phone not connected | Open Android Studio > AVD Manager > Start an emulator. Or connect phone via USB with USB debugging enabled. |
| Flutter app cannot reach `localhost:3000` | Android emulator uses its own network | Use `http://10.0.2.2:3000` as the API URL, not `localhost` |
| `npm run start:dev` fails with "port 3000 in use" | Previous NestJS instance still running | Kill the process: `lsof -i :3000` (macOS) or `netstat -ano \| findstr :3000` (Windows), then kill the PID |
| Python script returns "ModuleNotFoundError" | Virtual environment not activated, or wrong Python path | Activate venv before running, or set `PYTHON_PATH` in `.env` to the full venv Python path |
| `git push` rejected | Someone else pushed to the same branch | `git pull --rebase origin your-branch` then push again |
| Supabase returns "JWT expired" | Auth token expired during long dev session | Log out and log back in via the app. The app should auto-refresh tokens. |
| Google Maps shows grey tiles | API key not configured or API not enabled | Check `GOOGLE_MAPS_KEY` in mobile `.env`. Verify the Geocoding and Maps SDK APIs are enabled in Google Cloud Console. |
| `flutter pub get` fails | Dart SDK version mismatch | Run `flutter upgrade` or match the Flutter version in `.fvmrc` |
| NestJS cannot find Python | `PYTHON_PATH` env var wrong | Run `which python3` (macOS) or `where python` (Windows) and set that full path in `.env` |
| CORS error in Flutter | NestJS not allowing cross-origin requests | Add `app.enableCors()` in `backend/src/main.ts` |
