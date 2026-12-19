import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/l10n.dart';
import '../../services/cloud/cloud_save_service.dart';
import '../../l10n/arb_consts.dart';
import '../common/widgets.dart';

/// Настройки опционального WebDAV-облака для резервных копий сохранений.
class CloudBackupSection extends StatefulWidget {
  const CloudBackupSection({super.key, this.service});

  final CloudSaveService? service;

  @override
  State<CloudBackupSection> createState() => _CloudBackupSectionState();
}

class _CloudBackupSectionState extends State<CloudBackupSection> {
  late final CloudSaveService _service;
  final _urlController = TextEditingController();
  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _messageGood = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? CloudSaveService();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _loginController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final config = await _service.loadConfig();
    if (!mounted || config == null) return;
    _urlController.text = config.baseUrl;
    _loginController.text = config.username;
    _passwordController.text = config.password;
  }

  Future<void> _saveConfig() async {
    if (_busy) return;
    setState(() => _busy = true);
    final config = CloudSaveConfig(
      baseUrl: _urlController.text,
      username: _loginController.text,
      password: _passwordController.text,
    );
    try {
      await _service.saveConfig(config);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = config.isConfigured ? context.l10n.cloudSaved : context.l10n.cloudDisabled;
        _messageGood = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = context.l10n.cloudSaveFailed('$error');
        _messageGood = false;
      });
    }
  }

  Future<void> _clearConfig() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.clearConfig();
      if (!mounted) return;
      _urlController.clear();
      _loginController.clear();
      _passwordController.clear();
      setState(() {
        _busy = false;
        _message = ArbStrings.cloudCleared;
        _messageGood = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = context.l10n.cloudSaveFailed('$error');
        _messageGood = false;
      });
    }
  }

  Future<void> _testConnection() async {
    if (_busy) return;
    setState(() => _busy = true);
    final config = CloudSaveConfig(
      baseUrl: _urlController.text,
      username: _loginController.text,
      password: _passwordController.text,
    );
    try {
      await _service.testConnection(config);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = context.l10n.cloudConnected;
        _messageGood = true;
      });
    } on CloudSaveException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = context.l10n.cloudError(error.message);
        _messageGood = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = context.l10n.cloudConnectFailed('$error');
        _messageGood = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _messageGood ? AppColors.teal : AppColors.warning;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l10n.cloudSectionTitle, icon: Icons.cloud_outlined),
        const SizedBox(height: 4),
        Text(
          l10n.cloudSectionHint,
          style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.25),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('cloud-url'),
          controller: _urlController,
          enabled: !_busy,
          style: const TextStyle(fontSize: 11),
          decoration: InputDecoration(hintText: l10n.cloudUrlHint),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('cloud-username'),
                controller: _loginController,
                enabled: !_busy,
                style: const TextStyle(fontSize: 11),
                decoration: InputDecoration(hintText: l10n.cloudLoginHint),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: TextField(
                key: const ValueKey('cloud-password'),
                controller: _passwordController,
                enabled: !_busy,
                obscureText: true,
                style: const TextStyle(fontSize: 11),
                decoration: InputDecoration(hintText: l10n.cloudPasswordHint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 5,
          children: [
            FilledButton.icon(
              key: const ValueKey('cloud-save-config'),
              onPressed: _busy ? null : _saveConfig,
              icon: const Icon(Icons.save_outlined, size: 15),
              label: Text(l10n.cloudSaveButton),
            ),
            OutlinedButton.icon(
              key: const ValueKey('cloud-test-connection'),
              onPressed: _busy ? null : _testConnection,
              icon: const Icon(Icons.cloud_sync_outlined, size: 15),
              label: Text(l10n.cloudTestButton),
            ),
            OutlinedButton.icon(
              key: const ValueKey('cloud-clear-config'),
              onPressed: _busy ? null : _clearConfig,
              icon: const Icon(Icons.delete_outline_rounded, size: 15),
              label: const Text(ArbStrings.cloudClearButton),
            ),
          ],
        ),
        if (_message != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Text(
              _message!,
              key: const ValueKey('cloud-message'),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color, height: 1.25),
            ),
          ),
        ],
      ],
    );
  }
}
