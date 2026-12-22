import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'camera_home_page.dart';

const policyVersion = '1.2';

class ConsentGate extends StatefulWidget {
  const ConsentGate({
    super.key,
    this.directory = getApplicationSupportDirectory,
  });
  final Future<Directory> Function() directory;
  @override
  State<ConsentGate> createState() => _ConsentGateState();
}

class _ConsentGateState extends State<ConsentGate> {
  bool? accepted;
  bool busy = false;
  String? error;
  Future<File> get marker async =>
      File('${(await widget.directory()).path}/policy-version');

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    var agreed = false;
    try {
      final file = await marker;
      agreed =
          await file.exists() && await file.readAsString() == policyVersion;
    } catch (_) {
      agreed = false;
    }
    if (mounted) setState(() => accepted = agreed);
  }

  Future<void> _save(bool agree) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await marker;
      if (agree) {
        await file.writeAsString(policyVersion, flush: true);
      } else if (await file.exists()) {
        await file.delete();
      }
      if (mounted) setState(() => accepted = agree);
    } catch (_) {
      if (mounted) {
        setState(() => error = '无法更新本机协议记录，请检查可用空间并重试。');
        if (!agree) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error!)));
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _manage() async {
    final revoke = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const PolicyPage()));
    if (mounted && revoke == true) await _save(false);
  }

  @override
  Widget build(BuildContext context) {
    if (accepted == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (accepted!) {
      return CameraHomePage(cameras: const [], onPolicies: _manage);
    }
    return PolicyPage(onAccept: () => _save(true), busy: busy, error: error);
  }
}

class PolicyPage extends StatefulWidget {
  const PolicyPage({super.key, this.onAccept, this.error, this.busy = false});
  final VoidCallback? onAccept;
  final String? error;
  final bool busy;
  @override
  State<PolicyPage> createState() => _PolicyPageState();
}

class _PolicyPageState extends State<PolicyPage> {
  bool declined = false;
  Future<void> _read(String title, String path) async {
    final body = await rootBundle.loadString(path);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SelectableText(
                body.replaceAll(RegExp(r'^#+ ', multiLine: true), ''),
                style: const TextStyle(fontSize: 16, height: 1.65),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final welcome = widget.onAccept != null;
    return Scaffold(
      appBar: AppBar(title: Text(welcome ? '欢迎使用' : '协议与隐私')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          children: [
            const Icon(
              Icons.visibility_outlined,
              size: 60,
              color: Color(0xffceff59),
            ),
            const Text(
              'OddCam',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 32,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              '使用相机拍摄照片和静音视频。画面在本机处理，无需账号，不上传作品。保存的文件可能由系统相册同步。',
              style: TextStyle(fontSize: 16, height: 1.6),
            ),
            const SizedBox(height: 14),
            ListTile(
              title: const Text('用户协议'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _read('用户协议', 'TERMS.md'),
            ),
            ListTile(
              title: const Text('隐私政策'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _read('隐私政策', 'PRIVACY.md'),
            ),
            ListTile(
              title: const Text('开源许可'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'OddCam',
                applicationVersion: '1.2.0',
              ),
            ),
            const SizedBox(height: 18),
            if (widget.error != null) Text(widget.error!),
            if (welcome) ...[
              if (declined) const Text('未启用相机。你可以继续查看协议，或关闭应用。'),
              FilledButton(
                onPressed: widget.busy ? null : widget.onAccept,
                child: const Text('同意协议和隐私政策，申请相机权限'),
              ),
              TextButton(
                onPressed: widget.busy
                    ? null
                    : () => setState(() => declined = true),
                child: const Text('暂不同意'),
              ),
            ] else ...[
              const Text('撤回后将停止取景并返回欢迎页，不会删除已保存的作品。系统权限可在设备设置中关闭。'),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('撤回同意并关闭相机'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
