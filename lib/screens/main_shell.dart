import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl_phone_field/country_picker_dialog.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../services/location_tracking_service.dart';
import '../services/tab_navigation_service.dart';
import 'home_screen.dart';
import 'messages_screen.dart';
import 'offers_screen.dart';
import 'profile_screen.dart';

/// Root shell that keeps all 4 tabs alive in an [IndexedStack].
///
/// Tabs are never destroyed when the user switches between them — switching
/// is instant with zero widget rebuilds and zero Firestore calls.
///
/// Any screen can switch tabs by calling e.g. `TabNavigationService.goToOffers()`.
/// Each tab has its own [Navigator] so sub-navigation (chat detail, offer detail, etc.)
/// is scoped to that tab and the back button works correctly.
class MainShell extends StatefulWidget {
  final int initialTab;

  const MainShell({super.key, this.initialTab = TabNavigationService.tabHome});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Each tab gets its own Navigator key so sub-routes are tab-scoped.
  final _navKeys = [
    GlobalKey<NavigatorState>(), // 0 – Home
    GlobalKey<NavigatorState>(), // 1 – Offers
    GlobalKey<NavigatorState>(), // 2 – Messages
    GlobalKey<NavigatorState>(), // 3 – Profile
  ];

  late int _currentIndex;
  bool _checkedPhone = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    TabNavigationService.currentTab.value = widget.initialTab;
    TabNavigationService.hasActiveShell = true;
    TabNavigationService.currentTab.addListener(_onTabChanged);
    LocationTrackingService.instance.initialize();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 350), () {
        if (mounted) {
          _checkRequiredPhone();
        }
      });
    });
  }

  Future<void> _checkRequiredPhone() async {
    if (!mounted || _checkedPhone) return;
    _checkedPhone = true;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final docSnap = await FirebaseFirestore.instance
          .collection('profiles')
          .doc(user.uid)
          .get();

      if (!docSnap.exists) return;
      final profileData = docSnap.data() ?? <String, dynamic>{};
      final phone = (profileData['phone'] as String?)?.trim() ?? '';
      final authPhone = (user.phoneNumber ?? '').trim();

      if (phone.isEmpty && authPhone.isEmpty) {
        if (!mounted) return;
        await _promptRequiredPhoneModal(context, user.uid);
      }
    } catch (e) {
      debugPrint('Error checking phone in MainShell: $e');
    }
  }

  Future<void> _promptRequiredPhoneModal(BuildContext context, String uid) async {
    final phoneController = TextEditingController();
    String phoneComplete = '';
    String phoneCountryIso = 'CA';
    String phoneDialCode = '1';
    String? errorText;
    bool isSubmitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: StatefulBuilder(
            builder: (modalCtx, setModalState) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
                ),
                child: SafeArea(
                  top: false,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD7E4FF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(
                            LucideIcons.phoneCall,
                            color: Color(0xFF0F63FF),
                            size: 26,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Numéro de téléphone requis',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Pour meubler votre profil et continuer d\'utiliser l\'application, veuillez renseigner votre numéro de téléphone.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF475569),
                            fontSize: 14,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Theme(
                          data: Theme.of(modalCtx).copyWith(
                            canvasColor: Colors.white,
                            dialogTheme: DialogThemeData(
                              backgroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                          ),
                          child: IntlPhoneField(
                            controller: phoneController,
                            initialCountryCode: 'CA',
                            disableLengthCheck: true,
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                            dropdownTextStyle: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            pickerDialogStyle: PickerDialogStyle(
                              backgroundColor: Colors.white,
                              countryNameStyle: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                              countryCodeStyle: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              listTileDivider: const Divider(
                                thickness: 1,
                                height: 1,
                                color: Color(0xFFE6EEFB),
                              ),
                            ),
                            decoration: InputDecoration(
                              hintText: 'Numéro de téléphone *',
                              hintStyle: const TextStyle(
                                color: Color(0xFF8B98B3),
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                              filled: true,
                              fillColor: const Color(0xFFF8FBFF),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: const BorderSide(color: Color(0xFF0F63FF), width: 1.5),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 16,
                              ),
                            ),
                            dropdownIcon: const Icon(
                              LucideIcons.chevronDown,
                              color: Color(0xFF64748B),
                              size: 20,
                            ),
                            flagsButtonPadding: const EdgeInsets.only(left: 14),
                            showCountryFlag: true,
                            onChanged: (phone) {
                              phoneComplete = phone.completeNumber;
                              phoneCountryIso = phone.countryISOCode;
                              phoneDialCode = phone.countryCode.replaceAll('+', '');
                              if (errorText != null) {
                                setModalState(() => errorText = null);
                              }
                            },
                            onCountryChanged: (country) {
                              phoneCountryIso = country.code;
                              phoneDialCode = country.dialCode;
                              phoneComplete = '+${country.dialCode}${phoneController.text.trim()}';
                            },
                          ),
                        ),
                        if (errorText != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              errorText!,
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final number = phoneController.text.trim();
                                    if (number.isEmpty) {
                                      setModalState(() {
                                        errorText = 'Veuillez saisir votre numéro de téléphone.';
                                      });
                                      return;
                                    }
                                    final fullPhone = phoneComplete.isNotEmpty
                                        ? phoneComplete
                                        : '+$phoneDialCode$number';

                                    setModalState(() => isSubmitting = true);
                                    try {
                                      await FirebaseFirestore.instance
                                          .collection('profiles')
                                          .doc(uid)
                                          .set({
                                        'phone': fullPhone,
                                        'phoneNational': number,
                                        'phoneCountryIso': phoneCountryIso,
                                        'phoneDialCode': phoneDialCode,
                                        'updatedAt': FieldValue.serverTimestamp(),
                                      }, SetOptions(merge: true));

                                      if (modalCtx.mounted) {
                                        Navigator.pop(modalCtx);
                                      }
                                    } catch (e) {
                                      setModalState(() {
                                        isSubmitting = false;
                                        errorText = 'Erreur lors de la sauvegarde: $e';
                                      });
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0F63FF),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : const Text(
                                    'Valider et compléter mon compte',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );

    phoneController.dispose();
  }

  @override
  void dispose() {
    TabNavigationService.hasActiveShell = false;
    TabNavigationService.currentTab.removeListener(_onTabChanged);
    super.dispose();
  }

  void _onTabChanged() {
    if (mounted) {
      setState(() => _currentIndex = TabNavigationService.currentTab.value);
    }
  }

  /// Whether the shell itself should allow a system back pop (exit app).
  bool get _canPop {
    final nav = _navKeys[_currentIndex].currentState;
    if (nav != null && nav.canPop()) return false;
    return _currentIndex == TabNavigationService.tabHome;
  }

  void _onPopInvoked(bool didPop, Object? result) {
    if (didPop) return;
    final nav = _navKeys[_currentIndex].currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return;
    }
    if (_currentIndex != TabNavigationService.tabHome) {
      TabNavigationService.goToHome();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: _onPopInvoked,
      child: IndexedStack(
        index: _currentIndex,
        children: [
          _TabNavigator(
            navKey: _navKeys[0],
            child: const HomeScreen(requireAuth: false),
          ),
          _TabNavigator(
            navKey: _navKeys[1],
            child: const OffersScreen(),
          ),
          _TabNavigator(
            navKey: _navKeys[2],
            child: const MessagesScreen(),
          ),
          _TabNavigator(
            navKey: _navKeys[3],
            child: const ProfileScreen(),
          ),
        ],
      ),
    );
  }
}

/// Wraps a tab's root widget in its own [Navigator] so that sub-routes
/// (e.g. ChatDetailScreen, OfferDetailScreen) push within the tab.
class _TabNavigator extends StatelessWidget {
  final GlobalKey<NavigatorState> navKey;
  final Widget child;

  const _TabNavigator({required this.navKey, required this.child});

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navKey,
      onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => child),
    );
  }
}
