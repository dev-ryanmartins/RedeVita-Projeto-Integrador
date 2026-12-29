import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

class MaskFormatters {
  static final cpf = TextInputFormatter.withFunction(_maskCpf);
  static final cnpj = TextInputFormatter.withFunction(_maskCnpj);
  static final cep = TextInputFormatter.withFunction(_maskCep);
  static final date = TextInputFormatter.withFunction(_maskDate);
  static final phone = TextInputFormatter.withFunction(_maskPhone);
  static final crm = TextInputFormatter.withFunction(_maskCrm);

  static TextEditingValue _apply(String digits, List<int> pattern) {
    final buffer = StringBuffer();
    var i = 0;
    for (final p in pattern) {
      if (i >= digits.length) break;
      if (p == 1) {
        buffer.write(digits[i]);
        i++;
      } else {
        buffer.write(p == 0 ? '-' : '/');
      }
    }
    while (i < digits.length) {
      buffer.write(digits[i]);
      i++;
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  static String _digitsOnly(String input) =>
      input.replaceAll(RegExp(r'\D'), '');

  static TextEditingValue _maskCpf(TextEditingValue old, TextEditingValue next) {
    final d = _digitsOnly(next.text).substring(0, 11);
    if (d.isEmpty) return next.copyWith(text: '');
    return _apply(d, [1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1]);
  }

  static TextEditingValue _maskCnpj(TextEditingValue old, TextEditingValue next) {
    final d = _digitsOnly(next.text).substring(0, 14);
    if (d.isEmpty) return next.copyWith(text: '');
    return _apply(d, [1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1]);
  }

  static TextEditingValue _maskCep(TextEditingValue old, TextEditingValue next) {
    final d = _digitsOnly(next.text).substring(0, 8);
    if (d.isEmpty) return next.copyWith(text: '');
    if (d.length <= 5) return TextEditingValue(text: d);
    return TextEditingValue(text: '${d.substring(0, 5)}-${d.substring(5)}');
  }

  static TextEditingValue _maskDate(TextEditingValue old, TextEditingValue next) {
    final d = _digitsOnly(next.text).substring(0, 8);
    if (d.isEmpty) return next.copyWith(text: '');
    final buf = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 2 || i == 4) buf.write('/');
      buf.write(d[i]);
    }
    return TextEditingValue(text: buf.toString());
  }

  static TextEditingValue _maskPhone(TextEditingValue old, TextEditingValue next) {
    final d = _digitsOnly(next.text).substring(0, 11);
    if (d.isEmpty) return next.copyWith(text: '');
    if (d.length <= 2) return TextEditingValue(text: '($d');
    if (d.length <= 7) return TextEditingValue(text: '(${d.substring(0, 2)}) ${d.substring(2)}');
    return TextEditingValue(
      text: '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}',
    );
  }

  static TextEditingValue _maskCrm(TextEditingValue old, TextEditingValue next) {
    return TextEditingValue(text: next.text.toUpperCase());
  }
}

class AppTextField extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final bool obscureText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final int maxLines;
  final Widget? suffixIcon;
  final bool enabled;

  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.obscureText = false,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.onChanged,
    this.maxLines = 1,
    this.suffixIcon,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        validator: validator,
        onChanged: onChanged,
        maxLines: maxLines,
        enabled: enabled,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          suffixIcon: suffixIcon,
        ),
      ),
    );
  }
}

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool outlined;
  final bool danger;

  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.loading = false,
    this.outlined = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
              Text(label),
            ],
          );
    if (outlined) {
      return OutlinedButton(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: RedeVitaColors.primary,
          side: const BorderSide(color: RedeVitaColors.primary),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: child,
      );
    }
    if (danger) {
      return ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: RedeVitaColors.danger,
          foregroundColor: Colors.white,
        ),
        child: child,
      );
    }
    return ElevatedButton(onPressed: loading ? null : onPressed, child: child);
  }
}

class AppDropdown<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const AppDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}
