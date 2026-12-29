import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth.dart';
import '../../core/theme.dart';
import '../../shared/widgets/brand_logo.dart';
import '../../shared/widgets/inputs.dart';
import '../../shared/widgets/modals.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _cpfCtrl = TextEditingController();
  final _senhaCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  static const _demoSenha = 'RedeVita@2026';
  static const _demoContas = [
    ('Administrador', '11122233396'),
    ('Farmácia Central', '22211133304'),
    ('Farmácia Popular do Éden', '33311122240'),
    ('Médico (Dr. João)', '44455566619'),
    ('Médica (Dra. Helena)', '55566677720'),
    ('Paciente (Maria)', '66677788830'),
    ('Paciente (José)', '77788899941'),
    ('Paciente (Fernanda)', '88899900078'),
    ('Instituição (Lar S. Vicente)', '99900011112'),
    ('Instituição (Casa Esperança)', '10020030088'),
  ];

  @override
  void dispose() {
    _cpfCtrl.dispose();
    _senhaCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final ok = await ref
        .read(authControllerProvider.notifier)
        .login(_cpfCtrl.text, _senhaCtrl.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (!ok) {
      setState(() => _error = ref.read(authControllerProvider).error);
    } else {
      context.go('/dashboard');
    }
  }

  void _preencherDemo(String cpf) {
    _cpfCtrl.text = cpf;
    _senhaCtrl.text = _demoSenha;
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        color: const Color(0xFF0B0F17),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final ladoForm = _LoginForm(
                      cpfCtrl: _cpfCtrl,
                      senhaCtrl: _senhaCtrl,
                      obscure: _obscure,
                      loading: _loading,
                      error: _error,
                      onToggleObscure: () => setState(() => _obscure = !_obscure),
                      onSubmit: _submit,
                      onRecover: () => _showRecover(context),
                      onDemo: _preencherDemo,
                    );
                    if (constraints.maxWidth >= 860) {
                      return Container(
                        constraints: const BoxConstraints(minHeight: 560),
                        decoration: BoxDecoration(
                          color: RedeVitaColors.bgCard,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: RedeVitaColors.border),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 50, offset: Offset(0, 25))],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Row(
                          children: [
                            const Expanded(flex: 12, child: _LoginImageSide()),
                            Expanded(flex: 10, child: ladoForm),
                          ],
                        ),
                      );
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const RedeVitaLogo(iconHeight: 44, fontSize: 26),
                        const SizedBox(height: 20),
                        ladoForm,
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showRecover(BuildContext context) {
    final ctrl = TextEditingController();
    showAppSheet<void>(context, SheetScaffold(
      title: 'Recuperar senha',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Informe seu CPF ou e-mail cadastrado.',
              style: TextStyle(color: RedeVitaColors.textMuted)),
          const SizedBox(height: 12),
          AppTextField(label: 'CPF ou e-mail', controller: ctrl),
          AppButton(
            label: 'Enviar instruções',
            onPressed: () async {
              Navigator.of(context).pop();
              showAppSnack(context, 'Se o cadastro existir, enviaremos as instruções.');
            },
          ),
        ],
      ),
    ));
  }
}

class _LoginImageSide extends StatelessWidget {
  const _LoginImageSide();

  static const _features = [
    'Controle de estoque em tempo real',
    'Alerta de vencimento automático',
    'Histórico completo de doações',
    'Segurança e rastreabilidade',
  ];

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/images/login-bg.jpg', fit: BoxFit.cover),
        Container(color: Colors.black.withOpacity(0.45)),
        Padding(
          padding: const EdgeInsets.all(40),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.45),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withOpacity(0.15)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const RedeVitaLogo(iconHeight: 36, fontSize: 24),
                  const SizedBox(height: 12),
                  const Text('Gestão inteligente de medicamentos e doações.',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 15)),
                  const SizedBox(height: 16),
                  for (final f in _features)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: Color(0xFF38BDF8), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(f,
                                style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 14)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LoginForm extends StatelessWidget {
  final TextEditingController cpfCtrl;
  final TextEditingController senhaCtrl;
  final bool obscure;
  final bool loading;
  final String? error;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;
  final VoidCallback onRecover;
  final void Function(String cpf) onDemo;

  const _LoginForm({
    required this.cpfCtrl,
    required this.senhaCtrl,
    required this.obscure,
    required this.loading,
    required this.error,
    required this.onToggleObscure,
    required this.onSubmit,
    required this.onRecover,
    required this.onDemo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: RedeVitaColors.bgCard,
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 44),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Bem-vindo!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: RedeVitaColors.textMain)),
          const SizedBox(height: 6),
          const Text('Acesse sua conta para continuar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFA7B5C8), fontSize: 14)),
          const SizedBox(height: 28),
          if (error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: RedeVitaColors.danger.withOpacity(0.16),
                border: Border.all(color: RedeVitaColors.danger.withOpacity(0.4)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Color(0xFFFFB4B4), size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(error!, style: const TextStyle(color: Color(0xFFFFB4B4), fontSize: 13))),
                ],
              ),
            ),
          AppTextField(
            label: 'CPF ou E-mail',
            controller: cpfCtrl,
            hint: 'seu@email.com ou CPF',
            keyboardType: TextInputType.text,
            inputFormatters: [MaskFormatters.cpf],
          ),
          const SizedBox(height: 6),
          AppTextField(
            label: 'Senha',
            controller: senhaCtrl,
            hint: '••••••••',
            obscureText: obscure,
            suffixIcon: IconButton(
              icon: Icon(obscure ? Icons.visibility_off : Icons.visibility, size: 20, color: RedeVitaColors.textMuted),
              onPressed: onToggleObscure,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.shield_outlined, color: Color(0xFF38BDF8), size: 15),
                  SizedBox(width: 6),
                  Text('Ambiente seguro', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                ],
              ),
              GestureDetector(
                onTap: onRecover,
                child: const Text('Esqueceu a senha?',
                    style: TextStyle(color: Color(0xFF38BDF8), fontSize: 13, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [RedeVitaColors.primary, RedeVitaColors.primaryDark]),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: RedeVitaColors.primary.withOpacity(0.25), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: ElevatedButton.icon(
                onPressed: loading ? null : onSubmit,
                icon: loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.arrow_forward, color: Colors.white),
                label: Text(loading ? 'Entrando...' : 'Entrar no Sistema',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(child: Divider(color: Color(0xFF2D3748))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('PREENCHER CREDENCIAIS (DEMONSTRAÇÃO)',
                    style: TextStyle(color: Color(0xFF94A3B8).withOpacity(0.8), fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.8)),
              ),
              const Expanded(child: Divider(color: Color(0xFF2D3748))),
            ],
          ),
          const SizedBox(height: 6),
          const Text('Toque em um perfil para preencher CPF e senha.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (perfil, cpf) in _LoginPageState._demoContas)
                ActionChip(
                  label: Text(perfil, style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1))),
                  avatar: const Icon(Icons.person_outline, size: 14, color: Color(0xFF38BDF8)),
                  backgroundColor: Colors.white.withOpacity(0.05),
                  side: BorderSide(color: Colors.white.withOpacity(0.12)),
                  onPressed: () => onDemo(cpf),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text.rich(
            TextSpan(
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
              children: [
                const TextSpan(text: 'Não tem uma conta? '),
                WidgetSpan(
                  child: GestureDetector(
                    onTap: () => context.push('/register'),
                    child: const Text('Cadastre-se',
                        style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
