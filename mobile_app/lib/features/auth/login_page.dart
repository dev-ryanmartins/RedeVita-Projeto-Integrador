import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/auth.dart';
import '../../core/theme.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [RedeVitaColors.primary, Color(0xFF0284C7)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(Icons.medical_services, color: Colors.white, size: 36),
                  ),
                  const SizedBox(height: 20),
                  const Text('RedeVita',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: RedeVitaColors.primary)),
                  const SizedBox(height: 4),
                  const Text('Gestão de Medicamentos e Doações',
                      style: TextStyle(color: RedeVitaColors.textMuted)),
                  const SizedBox(height: 32),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppTextField(
                              label: 'CPF',
                              controller: _cpfCtrl,
                              hint: '000.000.000-00',
                              keyboardType: TextInputType.number,
                              inputFormatters: [MaskFormatters.cpf],
                            ),
                            AppTextField(
                              label: 'Senha',
                              controller: _senhaCtrl,
                              obscureText: _obscure,
                              onChanged: (_) {},
                              suffixIcon: IconButton(
                                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility,
                                    size: 20, color: RedeVitaColors.textMuted),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(_error!,
                                    style: const TextStyle(color: RedeVitaColors.danger, fontSize: 13)),
                              ),
                            AppButton(
                              label: 'Entrar',
                              icon: Icons.login,
                              loading: _loading,
                              onPressed: _submit,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 16,
                              children: [
                                TextButton(
                                  onPressed: () => context.push('/cadastro'),
                                  child: const Text('Criar conta'),
                                ),
                                TextButton(
                                  onPressed: () => _showRecover(context),
                                  child: const Text('Recuperar senha'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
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
              final api = ref.read(apiClientProvider);
              try {
                await api.post('/api/v1/auth/recover-password',
                    body: {'identificador': ctrl.text});
                if (context.mounted) {
                  Navigator.of(context).pop();
                  showAppSnack(context,
                      'Se o e-mail ou CPF estiver cadastrado, você receberá instruções.');
                }
              } catch (e) {
                if (context.mounted) showAppSnack(context, 'Erro ao solicitar recuperação.', error: true);
              }
            },
          ),
        ],
      ),
    ));
  }
}
