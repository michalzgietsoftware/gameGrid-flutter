# Przewodnik Integracji Flutter/Dart z GameGrid API

> ⚠️ **PLANNED FEATURE - NOT YET IMPLEMENTED**
>
> This guide describes integration with a **planned feature for v0.3.0** that is **not yet implemented**.
> The backend endpoints (`/api/auth/externalLogin`) and middleware modifications described below **do not exist** in the current codebase.
>
> **Before using this guide:**
> 1. Verify that v0.3.0 backend implementation is complete
> 2. Check `docs/planning/v0.3.0-mobile-auth-plan.md` for implementation status
> 3. Ensure all backend prerequisites are met (API key, rate limiting, Bearer token support)

Ten dokument zawiera praktyczne przykłady implementacji autentykacji mobilnej w aplikacji Flutter/Dart.

## 1. Setup Projektu

### 1.1. Zależności w `pubspec.yaml`

```yaml
dependencies:
  flutter:
    sdk: flutter
  http: ^1.1.0  # HTTP client
  flutter_secure_storage: ^9.0.0  # Bezpieczne przechowywanie tokenów
  flutter_dotenv: ^5.1.0  # Zarządzanie zmiennymi środowiskowymi
  supabase_flutter: ^2.0.0  # Opcjonalnie, dla refresh token logic
```

### 1.2. Konfiguracja `.env`

```env
# .env (dodaj do .gitignore!)
API_BASE_URL=https://yourdomain.com
MOBILE_API_KEY=your-secret-api-key-here

# ⚠️ SECURITY WARNING: This key will be embedded in the mobile app binary
# and can be extracted by determined attackers using reverse engineering tools
# (e.g., apktool, jadx, Hopper Disassembler). The API key is just ONE layer
# of defense, NOT the only security measure.
#
# Defense-in-depth strategy:
# 1. API Key validation (this file) - prevents casual abuse
# 2. Rate limiting (5 req/min) - prevents brute-force attacks
# 3. IP monitoring - detect suspicious patterns
# 4. Supabase RLS policies - ensure data access control
# 5. Regular key rotation:
#    - Mandatory: Every 6 months (Q2 and Q4)
#    - Maximum: 12 months (hard limit)
#    - See mobile-auth.md for rotation procedure
#
# For highly sensitive operations, consider:
# - Certificate pinning (prevent MITM attacks)
# - Device attestation:
#   * iOS: DeviceCheck API (verify app is running on genuine Apple device)
#   * Android: SafetyNet Attestation API / Play Integrity API
#   * Verifies device hasn't been rooted/jailbroken
#   * Confirms app hasn't been tampered with
# - Backend session management (revoke compromised sessions)
#
# Implementing device attestation (recommended for production):
# 1. Mobile app generates attestation token on login
# 2. Backend validates token with Apple/Google servers
# 3. Backend only proceeds if device/app integrity is confirmed
# 4. See: https://developer.apple.com/documentation/devicecheck
#       https://developer.android.com/google/play/integrity
```

### 1.3. Ładowanie zmiennych środowiskowych

```dart
// main.dart
import 'package:flutter_dotenv/flutter_dotenv.dart';

Future<void> main() async {
  await dotenv.load(fileName: ".env");
  runApp(MyApp());
}
```

## 2. Service Layer - Uwierzytelnianie

### 2.1. Model danych

```dart
// models/auth_models.dart

class LoginRequest {
  final String email;
  final String password;

  LoginRequest({required this.email, required this.password});

  Map<String, dynamic> toJson() => {
    'email': email,
    'password': password,
  };
}

class AuthResponse {
  final User user;
  final Session session;

  AuthResponse({required this.user, required this.session});

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(
      user: User.fromJson(json['user']),
      session: Session.fromJson(json['session']),
    );
  }
}

class User {
  final String id;
  final String email;

  User({required this.id, required this.email});

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      email: json['email'],
    );
  }
}

class Session {
  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final DateTime expiresAt;

  Session({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
  }) : expiresAt = DateTime.now().add(Duration(seconds: expiresIn));

  factory Session.fromJson(Map<String, dynamic> json) {
    return Session(
      accessToken: json['access_token'],
      refreshToken: json['refresh_token'],
      expiresIn: json['expires_in'],
    );
  }

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get needsRefresh => DateTime.now().isAfter(
    expiresAt.subtract(Duration(minutes: 5))
  );
}
```

### 2.2. Secure Storage Helper

```dart
// services/secure_storage_service.dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  static const _storage = FlutterSecureStorage();

  // Keys
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _expiresAtKey = 'expires_at';

  // Save tokens
  Future<void> saveTokens(Session session) async {
    await _storage.write(key: _accessTokenKey, value: session.accessToken);
    await _storage.write(key: _refreshTokenKey, value: session.refreshToken);
    await _storage.write(
      key: _expiresAtKey,
      value: session.expiresAt.toIso8601String(),
    );
  }

  // Read tokens
  Future<String?> getAccessToken() async {
    return await _storage.read(key: _accessTokenKey);
  }

  Future<String?> getRefreshToken() async {
    return await _storage.read(key: _refreshTokenKey);
  }

  Future<DateTime?> getExpiresAt() async {
    final expiresAtStr = await _storage.read(key: _expiresAtKey);
    if (expiresAtStr == null) return null;
    return DateTime.parse(expiresAtStr);
  }

  // Check if token needs refresh
  Future<bool> needsRefresh() async {
    final expiresAt = await getExpiresAt();
    if (expiresAt == null) return true;

    final now = DateTime.now();
    final fiveMinutesBeforeExpiry = expiresAt.subtract(Duration(minutes: 5));

    return now.isAfter(fiveMinutesBeforeExpiry);
  }

  // Clear all tokens (logout)
  Future<void> clearTokens() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _expiresAtKey);
  }
}
```

### 2.3. Auth Service

```dart
// services/auth_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../models/auth_models.dart';
import 'secure_storage_service.dart';

class AuthService {
  final String _baseUrl = dotenv.env['API_BASE_URL']!;
  final String _apiKey = dotenv.env['MOBILE_API_KEY']!;
  final SecureStorageService _storage = SecureStorageService();

  // Login
  Future<AuthResponse> login(LoginRequest request) async {
    final url = Uri.parse('$_baseUrl/api/auth/externalLogin');

    try {
      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': _apiKey,
        },
        body: jsonEncode(request.toJson()),
      );

      if (response.statusCode == 200) {
        final authResponse = AuthResponse.fromJson(jsonDecode(response.body));

        // Zapisz tokeny w secure storage
        await _storage.saveTokens(authResponse.session);

        return authResponse;
      } else if (response.statusCode == 401) {
        throw AuthException('Nieprawidłowy email lub hasło');
      } else if (response.statusCode == 429) {
        final retryAfter = response.headers['retry-after'] ?? '60';
        throw AuthException(
          'Zbyt wiele prób logowania. Spróbuj ponownie za $retryAfter sekund.'
        );
      } else if (response.statusCode == 400) {
        final error = jsonDecode(response.body);
        throw AuthException(error['message'] ?? 'Nieprawidłowe dane');
      } else {
        throw AuthException('Błąd serwera. Spróbuj ponownie później.');
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Błąd połączenia: ${e.toString()}');
    }
  }

  // Logout
  Future<void> logout() async {
    final accessToken = await _storage.getAccessToken();

    if (accessToken != null) {
      final url = Uri.parse('$_baseUrl/api/auth/logout');

      try {
        await http.post(
          url,
          headers: {
            'Authorization': 'Bearer $accessToken',
          },
        );
      } catch (e) {
        // Ignoruj błędy podczas wylogowania
        print('Logout error: $e');
      }
    }

    // Zawsze usuń tokeny lokalnie
    await _storage.clearTokens();
  }

  // Check if user is logged in
  Future<bool> isLoggedIn() async {
    final accessToken = await _storage.getAccessToken();
    return accessToken != null;
  }
}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);

  @override
  String toString() => message;
}
```

## 3. HTTP Interceptor - Automatyczne Bearer Token

### 3.1. API Client z Auto-Refresh

```dart
// services/api_client.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'secure_storage_service.dart';

class ApiClient {
  final String _baseUrl = dotenv.env['API_BASE_URL']!;
  final SecureStorageService _storage = SecureStorageService();

  // Generic GET request
  Future<http.Response> get(String path) async {
    return await _requestWithAuth(() async {
      final url = Uri.parse('$_baseUrl$path');
      final token = await _storage.getAccessToken();

      return await http.get(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );
    });
  }

  // Generic POST request
  Future<http.Response> post(String path, Map<String, dynamic> body) async {
    return await _requestWithAuth(() async {
      final url = Uri.parse('$_baseUrl$path');
      final token = await _storage.getAccessToken();

      return await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
    });
  }

  // Wrapper z auto-refresh logic
  Future<http.Response> _requestWithAuth(
    Future<http.Response> Function() request,
  ) async {
    // Sprawdź czy token wymaga odświeżenia
    if (await _storage.needsRefresh()) {
      await _refreshToken();
    }

    // Wykonaj request
    final response = await request();

    // Jeśli 401, spróbuj odświeżyć token i powtórz request
    if (response.statusCode == 401) {
      final refreshed = await _refreshToken();

      if (refreshed) {
        return await request(); // Powtórz request z nowym tokenem
      } else {
        throw ApiException('Session expired. Please login again.');
      }
    }

    return response;
  }

  // Refresh token logic
  // NOTE: Uses Supabase SDK DIRECTLY, NOT backend endpoint
  // Consistent with architecture decision in v0.3.0-mobile-auth-plan.md
  Future<bool> _refreshToken() async {
    final refreshToken = await _storage.getRefreshToken();
    if (refreshToken == null) return false;

    try {
      // Use Supabase Flutter SDK to refresh tokens
      // This communicates directly with Supabase Auth, NOT your backend
      final supabase = Supabase.instance.client;
      final response = await supabase.auth.refreshSession(refreshToken);

      if (response.session != null) {
        // Save new token pair
        final newSession = Session(
          accessToken: response.session!.accessToken,
          refreshToken: response.session!.refreshToken!,
          expiresIn: response.session!.expiresIn!,
        );
        await _storage.saveTokens(newSession);
        return true;
      }

      return false;
    } catch (e) {
      print('Refresh token error: $e');
      return false;
    }
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}
```

## 4. Przykład użycia w UI

### 4.1. Login Screen

```dart
// screens/login_screen.dart
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../models/auth_models.dart';

class LoginScreen extends StatefulWidget {
  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();

  bool _isLoading = false;
  String? _errorMessage;

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final request = LoginRequest(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      final authResponse = await _authService.login(request);

      // Nawiguj do dashboard po udanym logowaniu
      Navigator.pushReplacementNamed(context, '/dashboard');
    } on AuthException catch (e) {
      setState(() {
        _errorMessage = e.message;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Nieoczekiwany błąd: ${e.toString()}';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Logowanie')),
      body: Padding(
        padding: EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_errorMessage != null)
                Container(
                  padding: EdgeInsets.all(12),
                  margin: EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red.shade900),
                  ),
                ),
              TextFormField(
                controller: _emailController,
                decoration: InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Wprowadź email';
                  }
                  // RFC 5322 compliant email validation
                  final emailRegex = RegExp(
                    r'^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$'
                  );
                  if (!emailRegex.hasMatch(value)) {
                    return 'Nieprawidłowy format email';
                  }
                  return null;
                },
              ),
              SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                decoration: InputDecoration(
                  labelText: 'Hasło',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Wprowadź hasło';
                  }
                  return null;
                },
              ),
              SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _login,
                  child: _isLoading
                      ? CircularProgressIndicator(color: Colors.white)
                      : Text('Zaloguj się'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}
```

### 4.2. Leagues List Example

```dart
// services/leagues_service.dart
import 'dart:convert';
import 'api_client.dart';

class LeaguesService {
  final ApiClient _client = ApiClient();

  Future<List<League>> getLeagues() async {
    final response = await _client.get('/api/leagues');

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => League.fromJson(json)).toList();
    } else if (response.statusCode == 403) {
      throw ApiException('Brak uprawnień do listy lig');
    } else {
      throw ApiException('Błąd podczas pobierania lig');
    }
  }
}

class League {
  final String id;
  final String name;
  final String status;

  League({required this.id, required this.name, required this.status});

  factory League.fromJson(Map<String, dynamic> json) {
    return League(
      id: json['league_id'],
      name: json['name'],
      status: json['status'],
    );
  }
}
```

## 5. Best Practices

### 5.1. Token Refresh Strategy

✅ **Proaktywne odświeżanie**: Odśwież token 5 minut przed wygaśnięciem
```dart
if (await _storage.needsRefresh()) {
  await _refreshToken();
}
```

✅ **Reaktywne odświeżanie**: Odśwież token po otrzymaniu 401
```dart
if (response.statusCode == 401) {
  await _refreshToken();
  return await request(); // Retry
}
```

### 5.2. Bezpieczeństwo

✅ **NIGDY** nie commituj `.env` do repozytorium
```gitignore
# .gitignore
.env
```

✅ Używaj `flutter_secure_storage` dla tokenów (szyfrowanie na urządzeniu)

✅ Unikaj logowania tokenów w produkcji
```dart
if (kDebugMode) {
  print('Access token: $token');
}
```

✅ **Implementuj Certificate Pinning** (zapobiega atakom Man-in-the-Middle)
```dart
// Using http package with certificate pinning
import 'dart:io';
import 'package:http/io_client.dart';

class SecureHttpClient {
  static IOClient createSecureClient() {
    final context = SecurityContext.defaultContext;

    // Load your SSL certificate (PEM format)
    context.setTrustedCertificatesBytes(
      File('assets/certificates/yourdomain.pem').readAsBytesSync()
    );

    final httpClient = HttpClient(context: context)
      ..badCertificateCallback = (cert, host, port) {
        // PRODUCTION: Return false (reject invalid certificates)
        // DEV: Can return true for self-signed certs
        return false;
      };

    return IOClient(httpClient);
  }
}

// Usage in ApiClient
class ApiClient {
  late final http.Client _httpClient;

  ApiClient() {
    _httpClient = SecureHttpClient.createSecureClient();
  }

  Future<http.Response> get(String path) async {
    final url = Uri.parse('$_baseUrl$path');
    return await _httpClient.get(url, headers: {...});
  }
}
```

✅ **Wykrywaj zrootowane/jailbroken urządzenia**
```dart
// Using flutter_jailbreak_detection package
import 'package:flutter_jailbreak_detection/flutter_jailbreak_detection.dart';

class DeviceSecurityCheck {
  static Future<bool> isDeviceSecure() async {
    try {
      final jailbroken = await FlutterJailbreakDetection.jailbroken;
      final developerMode = await FlutterJailbreakDetection.developerMode;

      if (jailbroken || developerMode) {
        return false; // Device is compromised
      }

      return true;
    } catch (e) {
      // On error, assume device is secure (fail-open)
      // In high-security apps, fail-closed (return false)
      return true;
    }
  }

  static Future<void> enforceDeviceSecurity(BuildContext context) async {
    final isSecure = await isDeviceSecure();

    if (!isSecure) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text('Security Warning'),
          content: Text(
            'This app cannot run on rooted/jailbroken devices for security reasons.'
          ),
          actions: [
            TextButton(
              onPressed: () => SystemNavigator.pop(),
              child: Text('Exit'),
            ),
          ],
        ),
      );
    }
  }
}

// Call in main.dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Check device security before app starts
  final isSecure = await DeviceSecurityCheck.isDeviceSecure();
  if (!isSecure) {
    // Log security violation (optional)
    // Exit app or show warning
  }

  runApp(MyApp());
}
```

✅ **Obfuskacja kodu** (utrudnia reverse engineering)

**Android (ProGuard/R8):**
```gradle
// android/app/build.gradle
android {
    buildTypes {
        release {
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }
}
```

```proguard
# proguard-rules.pro
-keep class com.yourapp.** { *; }
-keepattributes *Annotation*
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Obfuscate API keys and sensitive strings
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
}
```

**iOS (Swift Obfuscation):**
```bash
# Use XCode's Build Settings:
# 1. "Strip Debug Symbols During Copy" = YES
# 2. "Strip Linked Product" = YES
# 3. "Deployment Postprocessing" = YES
# 4. "Make Strings Read-Only" = YES

# For additional obfuscation, use SwiftShield:
# https://github.com/rockbruno/swiftshield
```

**Flutter/Dart Obfuscation:**
```bash
# Build with obfuscation enabled
flutter build apk --obfuscate --split-debug-info=build/app/outputs/symbols
flutter build ios --obfuscate --split-debug-info=build/ios/outputs/symbols

# This will:
# - Rename classes, functions, and variables
# - Remove debug symbols
# - Save symbol maps for crash reporting (Sentry, Firebase Crashlytics)
```

✅ **Przechowuj API Key bezpieczniej** (alternatywa dla .env)
```dart
// Use flutter_dotenv for development
// Use native secure storage in production

class ApiKeyManager {
  static Future<String> getApiKey() async {
    if (kDebugMode) {
      // Development: Read from .env
      return dotenv.env['MOBILE_API_KEY']!;
    } else {
      // Production: Read from native keychain/keystore
      // Android: Android Keystore System
      // iOS: iOS Keychain
      const storage = FlutterSecureStorage();
      final key = await storage.read(key: 'mobile_api_key');

      if (key == null) {
        throw Exception('API key not found in secure storage');
      }

      return key;
    }
  }

  // Call this ONCE during first app launch (production build)
  static Future<void> initializeProductionApiKey() async {
    if (!kDebugMode) {
      const storage = FlutterSecureStorage();
      final existing = await storage.read(key: 'mobile_api_key');

      if (existing == null) {
        // Fetch from remote config service (Firebase Remote Config, etc.)
        // Or hardcode in native code (more secure than Dart)
        final key = await _fetchApiKeyFromRemoteConfig();
        await storage.write(key: 'mobile_api_key', value: key);
      }
    }
  }
}
```

### 5.3. Comprehensive Error Handling & Recovery

#### Network Failure Handling
```dart
class NetworkErrorHandler {
  static const int maxRetries = 3;
  static const Duration retryDelay = Duration(seconds: 2);

  static Future<T> withRetry<T>(
    Future<T> Function() operation, {
    int retryCount = 0,
  }) async {
    try {
      return await operation();
    } on SocketException catch (e) {
      // Network connectivity issue
      if (retryCount < maxRetries) {
        await Future.delayed(retryDelay * (retryCount + 1));
        return withRetry(operation, retryCount: retryCount + 1);
      }
      throw NetworkException('No internet connection. Please check your network.');
    } on TimeoutException {
      // Request timeout
      if (retryCount < maxRetries) {
        await Future.delayed(retryDelay);
        return withRetry(operation, retryCount: retryCount + 1);
      }
      throw NetworkException('Request timed out. Please try again.');
    } on http.ClientException catch (e) {
      // HTTP client errors
      throw NetworkException('Connection error: ${e.message}');
    }
  }
}
```

#### Re-Authentication Flow
```dart
class AuthRecovery {
  final AuthService _authService;
  final SecureStorage _storage;

  // Automatic re-authentication on 401
  Future<bool> attemptReAuth() async {
    try {
      // 1. Check if we have stored credentials
      final savedEmail = await _storage.getEmail();
      final savedPassword = await _storage.getPassword(); // If using biometric unlock

      if (savedEmail == null || savedPassword == null) {
        // No stored credentials - require manual login
        return false;
      }

      // 2. Attempt silent re-authentication
      final session = await _authService.login(savedEmail, savedPassword);
      if (session != null) {
        await _storage.saveTokens(session);
        return true;
      }

      return false;
    } catch (e) {
      // Re-auth failed - require manual login
      return false;
    }
  }

  // Force re-login with user interaction
  Future<void> forceReLogin(BuildContext context) async {
    // Clear corrupted tokens
    await _storage.clearAll();

    // Navigate to login screen
    Navigator.of(context).pushNamedAndRemoveUntil(
      '/login',
      (route) => false,
      arguments: {'message': 'Session expired. Please log in again.'},
    );
  }
}
```

#### Token Cleanup & Session Management
```dart
class SessionManager {
  final SecureStorage _storage;
  Timer? _sessionTimer;

  // Proactive session cleanup before expiry
  void startSessionMonitoring() {
    _sessionTimer?.cancel();
    _sessionTimer = Timer.periodic(Duration(minutes: 5), (timer) async {
      final session = await _storage.getSession();
      if (session == null) {
        timer.cancel();
        return;
      }

      // Check if token expires in next 5 minutes
      if (session.expiresIn.inMinutes <= 5) {
        // Proactively refresh
        await _refreshToken();
      }

      // Check if refresh token is expired
      if (session.refreshTokenExpired) {
        await _cleanupExpiredSession();
      }
    });
  }

  // Clean up expired sessions
  Future<void> _cleanupExpiredSession() async {
    await _storage.clearAll();
    // Notify user
    EventBus().fire(SessionExpiredEvent());
  }

  // Cleanup on logout
  Future<void> logout() async {
    _sessionTimer?.cancel();
    await _storage.clearAll();
    // Revoke token on backend (optional but recommended)
    try {
      await _authService.revokeToken();
    } catch (e) {
      // Silent fail - token will expire anyway
    }
  }
}
```

#### HTTP Status Code Handling
```dart
class ApiErrorHandler {
  static String getErrorMessage(int statusCode, [String? apiMessage]) {
    switch (statusCode) {
      case 400:
        return apiMessage ?? 'Invalid request. Please check your data.';
      case 401:
        return 'Authentication required. Please log in.';
      case 403:
        return 'Access denied. You don\'t have permission.';
      case 404:
        return 'Resource not found.';
      case 429:
        return 'Too many requests. Please wait a moment.';
      case 500:
        return 'Server error. Please try again later.';
      case 503:
        return 'Service temporarily unavailable.';
      default:
        return 'An error occurred. Please try again.';
    }
  }

  static Future<void> handleApiError(
    BuildContext context,
    int statusCode,
    String? apiMessage,
  ) async {
    final message = getErrorMessage(statusCode, apiMessage);

    if (statusCode == 401) {
      // Trigger re-authentication
      final reAuthSuccess = await AuthRecovery().attemptReAuth();
      if (!reAuthSuccess) {
        AuthRecovery().forceReLogin(context);
      }
      return;
    }

    if (statusCode == 429) {
      // Show rate limit dialog with retry timer
      _showRateLimitDialog(context, apiMessage);
      return;
    }

    // Show generic error
    _showErrorSnackbar(context, message);
  }
}
```

#### Retry Logic with Exponential Backoff
```dart
class RetryPolicy {
  static Future<T> exponentialBackoff<T>(
    Future<T> Function() operation, {
    int maxAttempts = 3,
    Duration initialDelay = const Duration(seconds: 1),
  }) async {
    int attempt = 0;

    while (attempt < maxAttempts) {
      try {
        return await operation();
      } catch (e) {
        attempt++;

        if (attempt >= maxAttempts) {
          throw e;
        }

        // Exponential backoff: 1s, 2s, 4s, 8s...
        final delay = initialDelay * pow(2, attempt - 1);
        await Future.delayed(delay);
      }
    }

    throw Exception('Max retry attempts reached');
  }
}

## 6. Testowanie

### 6.1. Unit Tests

```dart
// test/services/auth_service_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:your_app/services/auth_service.dart';

void main() {
  group('AuthService', () {
    test('login success returns AuthResponse', () async {
      // Mock HTTP client
      // Test login flow
    });

    test('login with invalid credentials throws AuthException', () async {
      // Test error handling
    });

    test('rate limiting throws appropriate exception', () async {
      // Test 429 response
    });
  });
}
```

### 6.2. Integration Tests

```dart
// integration_test/auth_flow_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('full auth flow', (tester) async {
    // 1. Launch app
    // 2. Enter credentials
    // 3. Tap login
    // 4. Verify navigation to dashboard
    // 5. Make authenticated request
    // 6. Logout
  });
}
```

## 7. Troubleshooting

### Problem: "X-API-Key is invalid"
**Rozwiązanie:** Sprawdź, czy klucz w `.env` jest identyczny z tym na backendzie

### Problem: "Token expired" natychmiast po logowaniu
**Rozwiązanie:** Sprawdź synchronizację czasu urządzenia

### Problem: 429 Too Many Requests
**Rozwiązanie:** Implementuj exponential backoff lub informuj użytkownika o odczekaniu

### Problem: CORS errors podczas testowania
**Rozwiązanie:** Netlify powinien obsługiwać CORS automatycznie. Sprawdź konfigurację projektu.

## 8. Referencje

- [Supabase Flutter SDK](https://supabase.com/docs/reference/dart)
- [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage)
- [HTTP package](https://pub.dev/packages/http)
- [GameGrid API Docs](./mobile-auth.md)
