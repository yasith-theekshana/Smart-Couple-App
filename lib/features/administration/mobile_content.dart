import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../household/household_data.dart';

const _platform = MethodChannel('smartcouple/administration');
const _cacheTime = Duration(minutes: 5);
bool get _android => defaultTargetPlatform == TargetPlatform.android;

String _label(BuildContext context, String en, String fr) =>
    context.languageCode == 'en' ? en : fr;
String _content(Map<String, dynamic> row, String key, String lang) {
  final other = row['${key}_en'] as String?;
  return lang == 'en' && other != null && other.trim().isNotEmpty
      ? other
      : (row['${key}_fr'] as String? ?? '');
}

Uri? publicHttps(Object? value) {
  final uri = value is String ? Uri.tryParse(value) : null;
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

enum ApkUpdate { none, optional, required }

ApkUpdate classifyApkUpdate(int installed, Map<String, dynamic> config) {
  final latest = config['latest_build'];
  final minimum = config['minimum_build'];
  if (latest is! int ||
      minimum is! int ||
      installed < 1 ||
      latest < minimum ||
      minimum < 1 ||
      installed >= latest ||
      publicHttps(config['apk_url']) == null) {
    return ApkUpdate.none;
  }
  return config['update_required'] == true && installed < minimum
      ? ApkUpdate.required
      : ApkUpdate.optional;
}

Future<bool> _reachableApk(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    for (var hop = 0; hop < 4; hop++) {
      final request = await client
          .headUrl(uri)
          .timeout(const Duration(seconds: 6));
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 6),
      );
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        final resolved = location == null
            ? null
            : publicHttps(uri.resolve(location).toString());
        if (resolved == null) return false;
        uri = resolved;
        continue;
      }
      final type = response.headers.contentType?.mimeType;
      return response.statusCode == 200 &&
          response.contentLength > 0 &&
          (type == 'application/vnd.android.package-archive' ||
              (type == 'application/octet-stream' &&
                  uri.path.toLowerCase().endsWith('.apk')));
    }
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
  return false;
}

Future<Set<String>> _dismissed(String group) async {
  if (!_android) return {};
  try {
    return (await _platform.invokeListMethod<String>('dismissed', group) ?? [])
        .toSet();
  } catch (_) {
    return {};
  }
}

Future<void> _remember(String group, String item) async {
  if (!_android) return;
  try {
    await _platform.invokeMethod<void>('dismiss', {
      'group': group,
      'item': item,
    });
  } catch (_) {
    // Continue to respect the in-memory dismissal for this session.
  }
}

final appReleaseProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final client = ref.watch(householdClientProvider);
  if (client == null) return null;
  return client
      .from('app_release_settings')
      .select(
        'latest_version,latest_build,minimum_build,apk_url,notes_fr,notes_en,update_required,support_email,support_url,support_phone',
      )
      .maybeSingle()
      .timeout(const Duration(seconds: 7));
}, retry: (_, _) => null);

class ApkUpdateHost extends ConsumerStatefulWidget {
  const ApkUpdateHost({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<ApkUpdateHost> createState() => _ApkUpdateHostState();
}

class _ApkUpdateHostState extends ConsumerState<ApkUpdateHost>
    with WidgetsBindingObserver {
  final _clock = Stopwatch()..start();
  Duration? _lastCheck;
  ApkUpdate _update = ApkUpdate.none;
  Map<String, dynamic>? _release;
  bool _checking = false;
  bool _downloadError = false;
  Timer? _recheck;
  int? _locallyDismissed;

  @override
  void initState() {
    super.initState();
    if (!_android) return;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_check());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recheck?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_check(force: _update == ApkUpdate.required));
    }
  }

  Future<void> _check({bool force = false}) async {
    if (_checking || ref.read(householdClientProvider) == null) return;
    final last = _lastCheck;
    if (!force && last != null && _clock.elapsed - last < _cacheTime) return;
    _checking = true;
    _lastCheck = _clock.elapsed;
    var update = ApkUpdate.none;
    Map<String, dynamic>? config;
    try {
      final installed = await _platform
          .invokeMethod<int>('buildNumber')
          .timeout(const Duration(seconds: 4));
      config = await ref.refresh(appReleaseProvider.future);
      if (installed != null && config != null) {
        update = classifyApkUpdate(installed, config);
        if (update == ApkUpdate.required) {
          if (!await _reachableApk(publicHttps(config['apk_url'])!)) {
            update = ApkUpdate.none;
          }
        } else if (update == ApkUpdate.optional &&
            (_locallyDismissed == config['latest_build'] ||
                (await _dismissed('apk'))
                    .contains('${config['latest_build']}'))) {
          update = ApkUpdate.none;
        }
      }
    } catch (_) {
      update = ApkUpdate.none;
    } finally {
      if (mounted) {
        _recheck?.cancel();
        if (update == ApkUpdate.required) {
          _recheck = Timer(_cacheTime, () => unawaited(_check(force: true)));
        }
        setState(() {
          _update = update;
          _release = config;
          _checking = false;
        });
      }
    }
  }

  Future<void> _download() async {
    final uri = publicHttps(_release?['apk_url']);
    try {
      if (uri == null ||
          !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('Could not open APK');
      }
      if (mounted) setState(() => _downloadError = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloadError = true;
        if (_update == ApkUpdate.required) _update = ApkUpdate.optional;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final release = _release;
    if (release == null || _update == ApkUpdate.none) return widget.child;
    final required = _update == ApkUpdate.required;
    final notes = _content(release, 'notes', context.languageCode);
    final panel = AppCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            required
                ? _label(context, 'Update required', 'Mise à jour requise')
                : _label(context, 'Update available', 'Mise à jour disponible'),
            style: AppTypography.heading(20),
          ),
          Text('${release['latest_version']} · Android APK'),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 130),
                child: SingleChildScrollView(child: Text(notes)),
              ),
            ),
          if (_downloadError)
            Text(
              _label(
                context,
                'Could not open the download.',
                'Impossible d’ouvrir le téléchargement.',
              ),
            ),
          AppButton(
            _label(context, 'Download update', 'Télécharger la mise à jour'),
            onPressed: _download,
          ),
          TextButton(
            onPressed: required
                ? (_checking ? null : () => unawaited(_check(force: true)))
                : () {
                    _locallyDismissed = release['latest_build'] as int;
                    unawaited(_remember('apk', '${release['latest_build']}'));
                    setState(() => _update = ApkUpdate.none);
                  },
            child: Text(
              required
                  ? context.strings.authRetry
                  : _label(context, 'Dismiss', 'Ignorer'),
            ),
          ),
        ],
      ),
    );
    if (required) {
      return Scaffold(
        backgroundColor: AppColors.cream,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: panel,
            ),
          ),
        ),
      );
    }
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 16,
          right: 16,
          child: SafeArea(
            child: Material(color: Colors.transparent, child: panel),
          ),
        ),
      ],
    );
  }
}

final mobileAnnouncementsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, uid) async {
      final client = ref.watch(householdClientProvider);
      if (client == null || client.auth.currentUser?.id != uid) return [];
      final now = DateTime.now().toUtc().toIso8601String();
      return client
          .from('app_announcements')
          .select(
            'id,title_fr,title_en,message_fr,message_en,kind,starts_at,expires_at',
          )
          .eq('status', 'published')
          .lte('starts_at', now)
          .or('expires_at.is.null,expires_at.gt.$now')
          .order('starts_at', ascending: false)
          .limit(25);
    }, retry: (_, _) => null);

final readAnnouncementsProvider =
    NotifierProvider.family<NotificationReadState, Set<String>, String>(
      (uid) => NotificationReadState('read-announcements-$uid'),
    );

final readWorkspaceNoticesProvider =
    NotifierProvider.family<NotificationReadState, Set<String>, String>(
      (uid) => NotificationReadState('read-workspace-notices-$uid'),
    );

class NotificationReadState extends Notifier<Set<String>> {
  NotificationReadState(this._group);

  final String _group;

  @override
  Set<String> build() {
    unawaited(_restore());
    return const {};
  }

  Future<void> _restore() async {
    final saved = await _dismissed(_group);
    if (ref.mounted && saved.isNotEmpty) state = {...saved, ...state};
  }

  void markRead(String id) {
    if (state.contains(id)) return;
    state = {...state, id};
    unawaited(_remember(_group, id));
  }
}

Future<void> _showAnnouncement(
  BuildContext context,
  String title,
  String message,
) => showAppSheet<void>(
  context: context,
  builder: (_) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [AppSheetTitle(title), Text(message), const AppSheetCancel()],
  ),
);

class MobileAnnouncementNotice extends ConsumerWidget {
  const MobileAnnouncementNotice({
    required this.uid,
    required this.row,
    super.key,
  });

  final String uid;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = _content(row, 'title', context.languageCode);
    final message = _content(row, 'message', context.languageCode);
    final date = DateTime.parse(row['starts_at'] as String).toLocal();
    final material = MaterialLocalizations.of(context);
    return ListTile(
      leading: const Icon(Icons.campaign_outlined),
      title: Text(title),
      subtitle: Text(
        '${material.formatMediumDate(date)} \u00b7 '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
      ),
      onTap: () {
        ref
            .read(readAnnouncementsProvider(uid).notifier)
            .markRead(row['id'] as String);
        _showAnnouncement(context, title, message);
      },
    );
  }
}

class MobileAnnouncements extends ConsumerStatefulWidget {
  const MobileAnnouncements({required this.uid, super.key});
  final String uid;
  @override
  ConsumerState<MobileAnnouncements> createState() =>
      _MobileAnnouncementsState();
}

class _MobileAnnouncementsState extends ConsumerState<MobileAnnouncements>
    with WidgetsBindingObserver {
  final _hidden = <String>{};
  Timer? _refresh;
  DateTime? _lastRefresh;
  bool _loaded = false;
  String get _group => 'announcements-${widget.uid}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _refresh = Timer.periodic(_cacheTime, (_) => _reload());
    _lastRefresh = DateTime.now();
  }

  Future<void> _load() async {
    final group = _group;
    final hidden = await _dismissed(group);
    if (mounted && group == _group) {
      setState(() {
        _hidden.addAll(hidden);
        _loaded = true;
      });
    }
  }

  void _reload() {
    if (mounted) {
      _lastRefresh = DateTime.now();
      ref.invalidate(mobileAnnouncementsProvider(widget.uid));
    }
  }

  @override
  void didUpdateWidget(covariant MobileAnnouncements old) {
    super.didUpdateWidget(old);
    if (old.uid != widget.uid) {
      _hidden.clear();
      _loaded = false;
      unawaited(_load());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        DateTime.now().difference(_lastRefresh ?? DateTime(1970)) >=
            _cacheTime) {
      _reload();
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref
        .watch(mobileAnnouncementsProvider(widget.uid))
        .asData
        ?.value;
    if (!_loaded || rows == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final row = rows.where((item) {
      final expiry = DateTime.tryParse(item['expires_at'] as String? ?? '');
      return !_hidden.contains(item['id']) &&
          (expiry == null || expiry.isAfter(now));
    }).firstOrNull;
    if (row == null) return const SizedBox.shrink();
    final id = row['id'] as String;
    final title = _content(row, 'title', context.languageCode);
    final message = _content(row, 'message', context.languageCode);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: () {
          ref.read(readAnnouncementsProvider(widget.uid).notifier).markRead(id);
          _showAnnouncement(context, title, message);
        },
        child: Row(
          children: [
            const Icon(Icons.campaign_outlined, color: AppColors.gold),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: AppTypography.heading(16))),
            IconButton(
              tooltip: _label(context, 'Dismiss', 'Ignorer'),
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() => _hidden.add(id));
                unawaited(_remember(_group, id));
              },
            ),
          ],
        ),
      ),
    );
  }
}

class PublishedSupport extends ConsumerWidget {
  const PublishedSupport({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appReleaseProvider).asData?.value;
    if (config == null) return const SizedBox.shrink();
    final email = config['support_email'] as String?;
    final website = publicHttps(config['support_url']);
    final phone = config['support_phone'] as String?;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (email != null) SelectableText(email),
          if (phone != null) SelectableText(phone),
          if (website != null)
            TextButton(
              onPressed: () async {
                try {
                  if (await launchUrl(
                    website,
                    mode: LaunchMode.externalApplication,
                  )) {
                    return;
                  }
                } catch (_) {}
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _label(
                          context,
                          'Could not open support.',
                          'Impossible d’ouvrir le support.',
                        ),
                      ),
                    ),
                  );
                }
              },
              child: Text(context.strings.accountSupport),
            ),
        ],
      ),
    );
  }
}
