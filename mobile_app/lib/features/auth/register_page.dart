import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth.dart';
import '../../shared/widgets/cards.dart';
import '../../shared/widgets/inputs.dart';
import '../../shared/widgets/modals.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _cpf = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _confirmar = TextEditingController();
  bool _lgpd = false;
  bool _loading = false;

  @override
  void dispose() {
    _nome.dispose();
    _cpf.dispose();
    _email.dispose();
    _senha.dispose();
    _confirmar.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_lgpd) {
      showAppSnack(context, 'É necessário aceitar a política de privacidade (LGPD).', error: true);
      return;
    }
    setState(() => _loading = true);
    final ok = await ref.read(authControllerProvider.notifier).register(
          nome: _nome.text,
          cpf: _cpf.text,
          email: _email.text,
          senha: _senha.text,
          confirmarSenha: _confirmar.text,
        );
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) {
      context.go('/dashboard');
    } else {
      showAppSnack(context, ref.read(authControllerProvider).error ?? 'Erro ao cadastrar.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Criar conta')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const PageHeader(title: 'Cadastro', subtitle: 'Crie sua conta de voluntário no RedeVita.'),
                        AppTextField(
                          label: 'Nome completo',
                          controller: _nome,
                          validator: (v) => (v == null || v.trim().length < 3) ? 'Informe seu nome' : null,
                        ),
                        AppTextField(
                          label: 'CPF',
                          controller: _cpf,
                          hint: '000.000.000-00',
                          keyboardType: TextInputType.number,
                          inputFormatters: [MaskFormatters.cpf],
                          validator: (v) {
                            final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                            return d.length == 11 ? null : 'CPF inválido';
                          },
                        ),
                        AppTextField(
                          label: 'E-mail (opcional)',
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                        ),
                        AppTextField(
                          label: 'Senha',
                          controller: _senha,
                          obscureText: true,
                          validator: (v) => (v == null || v.length < 8) ? 'Mínimo de 8 caracteres' : null,
                        ),
                        AppTextField(
                          label: 'Confirmar senha',
                          controller: _confirmar,
                          obscureText: true,
                          validator: (v) => v != _senha.text ? 'Senhas não coincidem' : null,
                        ),
                        CheckboxListTile(
                          value: _lgpd,
                          onChanged: (v) => setState(() => _lgpd = v ?? false),
                          title: const Text('Li e aceito a Política de Privacidade e o uso dos meus dados conforme a LGPD.',
                              style: TextStyle(fontSize: 12)),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                        const SizedBox(height: 8),
                        AppButton(label: 'Cadastrar', icon: Icons.person_add_alt, loading: _loading, onPressed: _submit),
                        TextButton(
                          onPressed: () => context.go('/login'),
                          child: const Text('Já tenho conta — Entrar'),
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
    );
  }
}
