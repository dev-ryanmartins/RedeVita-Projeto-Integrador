import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme.dart';

class RedeVitaLogo extends StatelessWidget {
  final double iconHeight;
  final double fontSize;

  const RedeVitaLogo({super.key, this.iconHeight = 30, this.fontSize = 20});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset('assets/images/logo.svg', height: iconHeight),
        const SizedBox(width: 2),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Rede', style: TextStyle(color: RedeVitaColors.primary, fontSize: fontSize, fontWeight: FontWeight.w700)),
              TextSpan(text: 'Vita', style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ],
    );
  }
}
