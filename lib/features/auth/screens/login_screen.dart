import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/firestore_service.dart';
import '../../../shared/models/models.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _rememberMe = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _loadSavedEmail();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authState = ref.read(currentUserProvider);
      authState.whenData((user) {
        if (user != null) context.go('/dashboard');
      });
    });
  }

  Future<void> _loadSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = prefs.getString('remembered_email');
    if (savedEmail != null && savedEmail.isNotEmpty) {
      setState(() {
        _emailController.text = savedEmail;
        _rememberMe = true;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      // Ensure user document exists
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await _ensureUserDocument(user);
      }
      final prefs = await SharedPreferences.getInstance();
      if (_rememberMe) {
        await prefs.setString('remembered_email', _emailController.text.trim());
      } else {
        await prefs.remove('remembered_email');
      }
      if (mounted) context.go('/dashboard');
    } on FirebaseAuthException catch (e) {
      setState(() {
        _error = _mapAuthError(e.code);
        _loading = false;
      });
    }
  }

  Future<void> _ensureUserDocument(User user) async {
    try {
      final service = FirestoreService();
      final existing = await service.getUser(user.uid);
      if (existing == null) {
        final model = UserModel(
          uid: user.uid,
          displayName: user.displayName ?? '',
          email: user.email ?? '',
          createdAt: DateTime.now(),
        );
        await service.createUser(model);
        debugPrint('[LOGIN] Created user document for ${user.uid}');
      }
    } catch (e) {
      debugPrint('[LOGIN] Warning: Could not ensure user document: $e');
      // Don't fail login if user document creation fails
    }
  }

  Future<void> _waitForAuthPropagation(User user) async {
    // Small delay to ensure auth state is fully propagated
    await Future.delayed(const Duration(milliseconds: 500));
    // Verify we can read the user document
    final service = FirestoreService();
    for (int i = 0; i < 5; i++) {
      try {
        final doc = await service.getUser(user.uid);
        if (doc != null) {
          debugPrint('[AUTH] Auth propagation confirmed');
          return;
        }
      } catch (_) {
        // Ignore, retry
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
    debugPrint('[AUTH] Auth propagation timeout, proceeding anyway');
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final provider = GoogleAuthProvider();
      provider.addScope('email');
      await FirebaseAuth.instance.signInWithPopup(provider);
      // Ensure user document exists
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await _ensureUserDocument(user);
      }
      if (mounted) context.go('/dashboard');
    } on FirebaseAuthException catch (e) {
      setState(() {
        _error = _mapAuthError(e.code);
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Google ile giriş sırasında bir hata oluştu.';
        _loading = false;
      });
    }
  }

  String _mapAuthError(String code) {
    switch (code) {
      case 'user-not-found':
        return 'Bu e-posta adresi ile kayıtlı kullanıcı bulunamadı.';
      case 'wrong-password':
        return 'Şifre hatalı.';
      case 'invalid-email':
        return 'Geçersiz e-posta adresi.';
      case 'invalid-credential':
        return 'Geçersiz kimlik bilgileri. E-posta veya şifre hatalı.';
      case 'user-disabled':
        return 'Bu hesap devre dışı bırakılmış.';
      case 'email-already-in-use':
        return 'Bu e-posta zaten kullanımda. Firebase Console > Authentication menüsünden bu kullanıcıyı silip tekrar deneyin.';
      case 'too-many-requests':
        return 'Çok fazla deneme yapıldı. Lütfen biraz bekleyip tekrar deneyin.';
      case 'operation-not-allowed':
        return 'Bu giriş yöntemi etkin değil. Firebase Console\'da Email/Password girişini etkinleştirin.';
      default:
        return 'Giriş hatası: $code';
    }
  }

  Future<void> _handleDevLogin() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      const devEmail = 'dev@billflow.com';
      const devPassword = 'dev123456';
      debugPrint('[DEV] Başlıyor: $devEmail');

      User? user;
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: devEmail,
          password: devPassword,
        );
        debugPrint('[DEV] Giriş başarılı');
        user = FirebaseAuth.instance.currentUser;
      } on FirebaseAuthException catch (e) {
        debugPrint('[DEV] Giriş hatası: ${e.code}');
        if (e.code == 'user-not-found' ||
            e.code == 'invalid-credential' ||
            e.code == 'wrong-password') {
          debugPrint(
            '[DEV] Kullanıcı bulunamadı veya şifre hatalı, oluşturulmaya çalışılıyor...',
          );
          try {
            final cred = await FirebaseAuth.instance
                .createUserWithEmailAndPassword(
                  email: devEmail,
                  password: devPassword,
                );
            await cred.user?.updateDisplayName('Geliştirici');
            debugPrint('[DEV] Kullanıcı oluşturuldu: ${cred.user?.uid}');
            user = cred.user;
          } on FirebaseAuthException catch (e2) {
            debugPrint('[DEV] Kullanıcı oluşturma hatası: ${e2.code}');
            if (e2.code == 'email-already-in-use') {
              debugPrint('[DEV] E-posta zaten kullanımda, kullanıcı mevcut');
              setState(() {
                _error =
                    'Bu e-posta zaten kullanımda ve şifre uyuşmuyor. Firebase Console > Authentication menüsünden dev@billflow.com kullanıcısını silip tekrar deneyin.';
                _loading = false;
              });
              return;
            }
            rethrow;
          }
        } else {
          rethrow;
        }
      }

      if (user != null) {
        debugPrint('[DEV] Mevcut kullanıcı: ${user.uid} - ${user.email}');
        // Ensure user document exists
        await _ensureUserDocument(user);
        // Wait for auth propagation
        await _waitForAuthPropagation(user);

        final service = FirestoreService();
        debugPrint('[DEV] Eski veriler temizleniyor...');
        try {
          await service.clearUserData(user.uid);
        } catch (e) {
          debugPrint(
            '[DEV] Warning: clearUserData failed (may be first run): $e',
          );
        }
        debugPrint('[DEV] Seed data başlatılıyor...');
        await service.seedDemoData(user.uid);
        debugPrint('[DEV] Seed data tamamlandı');
      }

      if (mounted) {
        debugPrint('[DEV] Dashboard\'a yönlendiriliyor');
        context.go('/dashboard');
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('[DEV] Firebase Auth hatası: ${e.code} - ${e.message}');
      setState(() {
        _error = _mapAuthError(e.code);
        _loading = false;
      });
    } catch (e, stackTrace) {
      debugPrint('[DEV] Genel hata: $e');
      debugPrint('[DEV] Stack: $stackTrace');
      setState(() {
        _error = 'Geliştirici girişi sırasında hata: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth > 768;

    return Scaffold(
      body: SizedBox.expand(
        child: isWide
            ? _buildWideLayout(context, isDark)
            : _buildNarrowLayout(context, isDark),
      ),
    );
  }

  Widget _buildWideLayout(BuildContext context, bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primaryContainerLight,
                  AppColors.primaryLight,
                ],
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(64),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              AppIcons.workflow,
                              color: Colors.white,
                              size: 44,
                            ),
                          ),
                          const SizedBox(height: 32),
                          const Text(
                            'BillFlow',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 40,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Finansal Egemenliğinizi Keşfedin',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 48),
                          _buildFeatureRow(
                            Icons.check_circle,
                            'Tüm faturalarınızı tek yerde takip edin',
                          ),
                          const SizedBox(height: 16),
                          _buildFeatureRow(
                            Icons.check_circle,
                            'Akıllı bütçe önerileri alın',
                          ),
                          const SizedBox(height: 16),
                          _buildFeatureRow(
                            Icons.check_circle,
                            'Kaçırılmış ödemeleri önleyin',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Container(
            color: isDark
                ? AppColors.backgroundDark
                : AppColors.backgroundLight,
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: _buildLoginForm(context, isDark),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNarrowLayout(BuildContext context, bool isDark) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: _buildLoginForm(context, isDark),
      ),
    );
  }

  Widget _buildLoginForm(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(48),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainerLight,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  AppIcons.workflow,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'Giriş Yap',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hesabınıza erişmek için bilgilerinizi girin',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight,
                ),
              ),
              const SizedBox(height: 32),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.errorLight.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.errorLight.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.errorLight,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-posta Adresi',
                  prefixIcon: Icon(AppIcons.mail, size: 20),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Şifre',
                  prefixIcon: const Icon(AppIcons.lock, size: 20),
                  suffixIcon: GestureDetector(
                    onTap: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    child: Icon(
                      _obscurePassword ? AppIcons.eyeOff : Icons.visibility,
                      size: 20,
                    ),
                  ),
                ),
                onSubmitted: (_) => _handleLogin(),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 4,
                children: [
                  Row(
                    children: [
                      Checkbox(
                        value: _rememberMe,
                        onChanged: (v) =>
                            setState(() => _rememberMe = v ?? false),
                        activeColor: AppColors.primaryContainerLight,
                      ),
                      Text(
                        'Beni Hatırla',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? AppColors.onSurfaceVariantDark
                              : AppColors.onSurfaceVariantLight,
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () {},
                    child: const Text(
                      'Şifremi Unuttum',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _loading ? null : _handleLogin,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryContainerLight,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Giriş Yap',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _handleGoogleSignIn,
                icon: const Icon(AppIcons.chrome, size: 20),
                label: const Text('Google ile Devam Et'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _handleDevLogin,
                  icon: const Icon(Icons.code, size: 20),
                  label: const Text('Geliştirici Girişi'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    foregroundColor: AppColors.billAmber,
                    side: const BorderSide(color: AppColors.billAmber),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Wrap(
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                children: [
                  Text(
                    'Hesabınız yok mu? ',
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/signup'),
                    child: const Text(
                      'Kayıt Ol',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      ],
    );
  }
}
