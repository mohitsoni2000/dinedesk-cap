import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Whether the operator is signing in with a mobile phone number or a
/// desk-issued employee ID (such as `EMP001`).
enum LoginIdentifierMode {
  phone,
  employeeId;

  static final RegExp _hasLetter = RegExp(r'[A-Za-z]');

  /// Infers the most likely input mode for a saved identifier string.
  static LoginIdentifierMode infer(String value) =>
      _hasLetter.hasMatch(value.trim()) ? employeeId : phone;

  String get toggleLabel => switch (this) {
        phone => 'Phone Number',
        employeeId => 'EMP ID',
      };

  String get fieldLabel => switch (this) {
        phone => 'PHONE NUMBER',
        employeeId => 'EMPLOYEE ID',
      };

  String get hintText => switch (this) {
        phone => 'e.g. 9876543210',
        employeeId => 'e.g. EMP001',
      };

  TextInputType get keyboardType => switch (this) {
        phone => TextInputType.phone,
        employeeId => TextInputType.text,
      };

  TextCapitalization get textCapitalization => switch (this) {
        phone => TextCapitalization.none,
        employeeId => TextCapitalization.characters,
      };

  IconData get icon => switch (this) {
        phone => Icons.phone_android_rounded,
        employeeId => Icons.badge_outlined,
      };

  String get emptyError => switch (this) {
        phone => 'Enter your phone number',
        employeeId => 'Enter your employee ID',
      };

  String get emptyErrorWithPin => switch (this) {
        phone => 'Enter your phone number and PIN',
        employeeId => 'Enter your employee ID and PIN',
      };
}

/// Keeps separate per-mode drafts so toggling between Phone and EMP ID does not
/// carry digits into the EMP box or discard an already-entered value.
class LoginIdentifierDrafts {
  String _phone = '';
  String _employeeId = '';

  LoginIdentifierMode seed(String saved, TextEditingController controller) {
    final mode = LoginIdentifierMode.infer(saved);
    if (mode == LoginIdentifierMode.phone) {
      _phone = saved;
    } else {
      _employeeId = saved;
    }
    controller.value = TextEditingValue(
      text: saved,
      selection: TextSelection.collapsed(offset: saved.length),
    );
    return mode;
  }

  LoginIdentifierMode switchMode({
    required LoginIdentifierMode current,
    required LoginIdentifierMode next,
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool Function() isMounted,
  }) {
    if (current == next) return next;
    if (current == LoginIdentifierMode.phone) {
      _phone = controller.text;
    } else {
      _employeeId = controller.text;
    }
    final restored =
        next == LoginIdentifierMode.phone ? _phone : _employeeId;
    controller.value = TextEditingValue(
      text: restored,
      selection: TextSelection.collapsed(offset: restored.length),
    );
    // Cycle focus so Android/iOS soft keyboards immediately switch between the
    // numeric phone dialpad and the alphanumeric QWERTY keyboard.
    if (focusNode.hasFocus) {
      focusNode.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isMounted() && focusNode.canRequestFocus) {
          focusNode.requestFocus();
        }
      });
    }
    return next;
  }
}

/// Segmented pill toggle allowing operators to switch login input between
/// Phone Number and Employee ID (`EMP...`).
class LoginIdentifierToggle extends StatelessWidget {
  final LoginIdentifierMode mode;
  final ValueChanged<LoginIdentifierMode> onChanged;
  final bool darkSurface;

  const LoginIdentifierToggle({
    super.key,
    required this.mode,
    required this.onChanged,
    this.darkSurface = false,
  });

  @override
  Widget build(BuildContext context) {
    final trackBg = darkSurface
        ? Colors.white.withValues(alpha: 0.06)
        : context.palette.ink05;
    final trackBorder = darkSurface
        ? Colors.white.withValues(alpha: 0.12)
        : context.palette.hairline;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: trackBg,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: trackBorder),
      ),
      child: Row(
        children: [
          for (final option in LoginIdentifierMode.values)
            Expanded(
              child: _SegmentButton(
                key: ValueKey<String>(
                  option == LoginIdentifierMode.phone
                      ? 'login-mode-phone'
                      : 'login-mode-emp',
                ),
                option: option,
                selected: mode == option,
                darkSurface: darkSurface,
                onTap: () => onChanged(option),
              ),
            ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final LoginIdentifierMode option;
  final bool selected;
  final bool darkSurface;
  final VoidCallback onTap;

  const _SegmentButton({
    super.key,
    required this.option,
    required this.selected,
    required this.darkSurface,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final inactiveColor = darkSurface
        ? Colors.white.withValues(alpha: 0.65)
        : context.palette.ink70;
    final fgColor = selected ? Colors.white : inactiveColor;

    return Semantics(
      button: true,
      selected: selected,
      label: option.toggleLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.terra500 : Colors.transparent,
            borderRadius: const BorderRadius.all(AppRadii.sm),
            boxShadow: selected ? AppShadows.terraGlow : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(option.icon, size: 15, color: fgColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  option.toggleLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
