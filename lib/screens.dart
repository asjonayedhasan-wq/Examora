// Examelia screens (Bengali UI, warm teal + amber, offline).

import 'dart:async';
import 'dart:convert';
import 'web_update_stub.dart'
    if (dart.library.js_interop) 'web_update_web.dart';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show kIsWeb, visibleForTesting, compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show
        Clipboard,
        ClipboardData,
        FilteringTextInputFormatter,
        TextInputFormatter;
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'author_screens.dart';
import 'data.dart';
import 'download_engine.dart';
import 'english_sample.dart';
import 'i18n.dart';
import 'math_text.dart';
import 'pack_file_stub.dart' if (dart.library.io) 'pack_file_io.dart';
import 'paper_pdf.dart';
import 'periodic_table.dart';
import 'store.dart';
import 'theme.dart';

// Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে; HSC প্রশ্ন Admission-এ নয়।
// এই helper data.dart-তেও আছে; এখানে আবার রাখা হলো যাতে কোনো একটা
// ফাইল GitHub-এ না পৌঁছালেও build না ভাঙে (local definition-ই আগে
// ব্যবহৃত হয়, imported-টা ঢাকা পড়ে — Dart-এ এটা বৈধ)।
bool classVisibleIn(int storedClassNo, int wantClassNo) {
  final int stored = normalizeClassNo(storedClassNo);
  final int want = normalizeClassNo(wantClassNo);
  if (stored == want) return true;
  // একমুখী alias: Admission (13) প্রশ্ন HSC (11)-তেও দেখাবে,
  // কিন্তু HSC প্রশ্ন Admission-এ কখনোই নয়।
  return stored == 13 && want == 11;
}

List<int> visibleClassNos(int wantClassNo) {
  final int want = normalizeClassNo(wantClassNo);
  if (want == 9) return const <int>[9, 10];
  if (want == 11) return const <int>[11, 12, 13];
  if (want == 13) return const <int>[13]; // Admission: শুধু Admission
  return <int>[want];
}

/// নিচের ট্যাব বদলানোর জন্য (সেট সেভ হলে সেভ করা ট্যাবে যাওয়া)।
final ValueNotifier<int> exameliaTab = ValueNotifier<int>(0);

/// Home section: false=SSC/HSC/Admission (default), true=Class 1-8.
final ValueNotifier<bool> homeJuniorSection = ValueNotifier<bool>(false);

/// পরিচালনা বাটন: শুধু server-verified author login-এ দেখায়,
/// সাধারণ user কখনো দেখবে না। হালকা — tap না করলে কিছু load হয় না।
Widget managementButton(BuildContext context) {
  AuthController.instance.ensureAuthorRoleRefresh();
  return AnimatedBuilder(
    animation: AuthController.instance,
    builder: (BuildContext context, Widget? child) =>
        AuthController.instance.isAuthor
            ? IconButton(
                tooltip: tr('পরিচালনা', 'Management'),
                icon: const Icon(Icons.admin_panel_settings),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AuthorDashboardScreen(),
                  ),
                ),
              )
            : const SizedBox.shrink(),
  );
}

String _mbText(int bytes) {
  if (bytes <= 0) return '—';
  final double mb = bytes / 1048576;
  final String s = mb >= 10 ? mb.toStringAsFixed(0) : mb.toStringAsFixed(1);
  return isEn ? '$s MB' : '${bnNum(double.parse(s).round())} MB';
}

/// Author Download centre: Class 1–8, SSC, HSC, Admission —
/// মোট প্রশ্ন/MB, percent, pause/resume/cancel/delete,
/// নতুন প্রশ্ন এলে delta/full update (app নিজে ঠিক করে)।
class DownloadCentreScreen extends StatefulWidget {
  const DownloadCentreScreen({super.key});
  @override
  State<DownloadCentreScreen> createState() => _DownloadCentreScreenState();
}

class _DownloadCentreScreenState extends State<DownloadCentreScreen> {
  static const List<int> _classes = <int>[1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13];
  final Map<int, Future<dynamic>> _info = <int, Future<dynamic>>{};
  int _totalStorage = 0;

  @override
  void initState() {
    super.initState();
    unawaited(AuthController.instance.ensureDownloadEngine());
    unawaited(_loadStorage());
  }

  Future<void> _loadStorage() async {
    final int bytes = await Store.instance.packStorageBytes();
    if (mounted) setState(() => _totalStorage = bytes);
  }

  Future<dynamic> _infoFor(int classNo) => _info.putIfAbsent(
      classNo, () => AuthController.instance.classDownloadInfo(classNo));

  void _refreshInfo(int classNo) {
    setState(() => _info.remove(classNo));
    unawaited(_loadStorage());
  }

  Future<void> _startDownload(int classNo, int totalBytes) async {
    // বড় download শুরুর আগে আকার জানিয়ে confirm (এক tap)।
    if (totalBytes > 10 * 1048576) {
      final bool? go = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          title: Text(tr('Download শুরু করবে?', 'Start download?')),
          content: Text(tr(
              'প্রায় ${_mbText(totalBytes)} নামবে। মাঝপথে internet গেলে হয়ে যাওয়া অংশ থাকবে, internet এলে নিজে নিজেই বাকিটা নামবে।',
              'About ${_mbText(totalBytes)} will download. If internet drops, progress is kept and resumes automatically.')),
          actions: <Widget>[
            TextButton(
                onPressed: () => Navigator.of(c).pop(false),
                child: Text(tr('পরে করব', 'Later'))),
            ElevatedButton(
                onPressed: () => Navigator.of(c).pop(true),
                child: Text(tr('Download করো', 'Download'))),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    unawaited(AuthController.instance
        .enqueueClassDownload(classNo)
        .then((_) => _refreshInfo(classNo)));
  }

  Future<void> _deleteClass(int classNo, int storageBytes) async {
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(tr('Download মুছে ফেলবে?', 'Delete download?')),
        content: Text(tr(
            '${className(classNo)}-এর নামানো প্রশ্ন মুছে যাবে (${_mbText(storageBytes)} জায়গা মুক্ত হবে)। আবার download করা যাবে।',
            'Downloaded ${className(classNo)} questions will be removed (${_mbText(storageBytes)} freed). You can download again.')),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: Text(tr('না', 'No'))),
          ElevatedButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: Text(tr('মুছে ফেলো', 'Delete'))),
        ],
      ),
    );
    if (go != true) return;
    await DownloadEngine.instance.cancel(AuthController.classJobId(classNo));
    await DownloadEngine.instance.removeJob(AuthController.classJobId(classNo));
    await Store.instance.deleteClassDownloads(classNo);
    _refreshInfo(classNo);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(tr('ডাউনলোড', 'Download')),
          actions: <Widget>[fontSizeTopButton()]),
      body: AnimatedBuilder(
        animation: Listenable.merge(
            <Listenable>[DownloadEngine.instance, Store.instance]),
        builder: (BuildContext context, Widget? child) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: _classes.length + 1,
                itemBuilder: (BuildContext context, int i) {
                  if (i > 0) {
                    return RepaintBoundary(child: _classCard(_classes[i - 1]));
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        tr('মোট নামানো: ${_mbText(_totalStorage)}',
                            'Total downloaded: ${_mbText(_totalStorage)}'),
                        style:
                            TextStyle(fontWeight: FontWeight.w800, color: kInk),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('Download চলার সময় অন্য জায়গায় গেলেও চলতে থাকবে। App বন্ধ হলে থামবে, খুললেই যেখান থেকে থেমেছিল সেখান থেকে নিজে শুরু হবে।',
                            'Downloads keep running while you use the app. If the app closes, they resume automatically when reopened.'),
                        style: TextStyle(color: kMuted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 12),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _classCard(int classNo) {
    final DownloadJob? job =
        DownloadEngine.instance.jobById(AuthController.classJobId(classNo));
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: FutureBuilder<dynamic>(
        future: _infoFor(classNo),
        builder: (BuildContext context, AsyncSnapshot<dynamic> snap) {
          final dynamic info = snap.data;
          final int totalQ = info?.totalQuestions ?? 0;
          final int totalB = info?.totalBytes ?? 0;
          final int downloadedQ = info?.downloadedQuestions ?? 0;
          final int storageB = info?.storageBytes ?? 0;
          final DownloadUpdatePlan? plan = info?.plan;
          final bool hasManifest = info?.hasManifest ?? false;
          final bool downloaded = downloadedQ > 0;
          final bool updateAvailable =
              downloaded && plan != null && plan.mode.isNotEmpty;
          final bool running = job != null && job.isRunning;
          String firstError = 'DL-FAILED';
          if (job != null) {
            for (final DownloadUnit u in job.units) {
              if (u.state == DownloadUnitState.failed &&
                  u.lastError.isNotEmpty) {
                firstError = u.lastError;
                break;
              }
            }
          }
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(className(classNo),
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: kInk)),
                    ),
                    Text(
                      snap.connectionState == ConnectionState.waiting &&
                              info == null
                          ? tr('হিসাব হচ্ছে…', 'Checking…')
                          : hasManifest
                              ? tr(
                                  '${numStr(totalQ)}টি প্রশ্ন · ${_mbText(totalB)}',
                                  '$totalQ questions · ${_mbText(totalB)}')
                              : tr('pack তৈরি হয়নি — database থেকে নামবে',
                                  'No pack yet — downloads from database'),
                      style: TextStyle(color: kMuted, fontSize: 12.5),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (job != null &&
                    job.state != DownloadJobState.done) ...<Widget>[
                  LinearProgressIndicator(
                      value: job.percent / 100, minHeight: 8),
                  const SizedBox(height: 6),
                  Text(
                    job.state == DownloadJobState.waitingNetwork
                        ? tr(
                            'Internet নেই — ${numStr(job.percent)}% হয়ে আছে, internet এলে নিজে নিজেই বাকিটা নামবে',
                            'No internet — ${job.percent}% done, resumes automatically when internet returns')
                        : job.state == DownloadJobState.paused
                            ? tr('${numStr(job.percent)}% · থামানো আছে',
                                '${job.percent}% · paused')
                            : job.state == DownloadJobState.failed
                                ? tr(
                                    '${numStr(job.percent)}% · ${numStr(job.failedUnits)}টা বিষয় হয়নি — আবার চেষ্টা করো ($firstError)',
                                    '${job.percent}% · ${job.failedUnits} subjects failed — retry ($firstError)')
                                : tr(
                                    '${numStr(job.percent)}% · ${numStr(job.doneQuestions)}/${numStr(job.totalQuestions)}টি প্রশ্ন · ${_mbText(job.doneBytes)}/${_mbText(job.totalBytes)}',
                                    '${job.percent}% · ${job.doneQuestions}/${job.totalQuestions} questions · ${_mbText(job.doneBytes)}/${_mbText(job.totalBytes)}'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  if (job.updateMode.isNotEmpty)
                    Text(
                      job.updateMode == 'delta'
                          ? tr(
                              'শুধু নতুন/বদলানো অংশ নামছে (${numStr(job.newQuestions)}টি নতুন প্রশ্ন)',
                              'Downloading only the new/changed part (${job.newQuestions} new questions)')
                          : tr('পুরো re-download হচ্ছে (অনেক কিছু বদলেছে)',
                              'Full re-download (much has changed)'),
                      style: TextStyle(color: kMuted, fontSize: 12.5),
                    ),
                ] else if (updateAvailable)
                  Text(
                    tr('নামানো আছে ✓ · ${numStr(downloadedQ)}টি প্রশ্ন · ফোনে ${_mbText(storageB)} · নতুন প্রশ্ন যোগ হয়েছে (${numStr(plan.newQuestions)}টি)',
                        'Downloaded ✓ · $downloadedQ questions · ${_mbText(storageB)} on phone · new questions added (${plan.newQuestions})'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  )
                else if (downloaded)
                  Text(
                    tr('নামানো আছে ✓ · ${numStr(downloadedQ)}টি প্রশ্ন · ফোনে ${_mbText(storageB)} · offline চলবে',
                        'Downloaded ✓ · $downloadedQ questions · ${_mbText(storageB)} on phone · works offline'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    // Failed/paused/waiting job-এ একটাই কাজ:
                    // Resume। Download+Resume একসঙ্গে নয়।
                    if (!running &&
                        job?.state != DownloadJobState.paused &&
                        job?.state != DownloadJobState.failed &&
                        job?.state != DownloadJobState.waitingNetwork)
                      ElevatedButton.icon(
                        onPressed: () => _startDownload(classNo, totalB),
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: Text(updateAvailable
                            ? tr('আপডেট ডাউনলোড করুন', 'Download update')
                            : tr('Download', 'Download')),
                      ),
                    if (running &&
                        job!.state != DownloadJobState.waitingNetwork)
                      OutlinedButton(
                        onPressed: () => DownloadEngine.instance
                            .pause(AuthController.classJobId(classNo)),
                        child: Text(tr('থামাও', 'Pause')),
                      ),
                    if (job?.state == DownloadJobState.paused ||
                        job?.state == DownloadJobState.failed ||
                        job?.state == DownloadJobState.waitingNetwork)
                      ElevatedButton(
                        onPressed: () => DownloadEngine.instance
                            .resume(AuthController.classJobId(classNo)),
                        child:
                            Text(job!.state == DownloadJobState.waitingNetwork
                                ? tr('এখনই চেষ্টা করো', 'Try now')
                                : job.state == DownloadJobState.failed
                                    ? tr('আবার চেষ্টা করো', 'Retry')
                                    : tr('আবার চালাও', 'Resume')),
                      ),
                    if (running || job?.state == DownloadJobState.paused)
                      OutlinedButton(
                        onPressed: () => DownloadEngine.instance
                            .cancel(AuthController.classJobId(classNo)),
                        child: Text(tr('বাদ দাও', 'Cancel')),
                      ),
                    if (downloaded && !running)
                      OutlinedButton.icon(
                        onPressed: () => _deleteClass(classNo, storageB),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: Text(tr('Delete', 'Delete')),
                      ),
                  ],
                ),
                if (job != null && job.units.length > 1)
                  ExpansionTile(
                    // Failed হলে নিজে খুলে থাকবে: কোন subject
                    // কোন code-এ আটকাল screenshot-এই দেখা যাবে।
                    initiallyExpanded: job.state == DownloadJobState.failed,
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                        tr('বিষয় ধরে অবস্থা (${numStr(job.doneUnits)}/${numStr(job.units.length)})',
                            'Subject status (${job.doneUnits}/${job.units.length})'),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    children: <Widget>[
                      for (final DownloadUnit u in job.units)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            u.isDone
                                ? Icons.check_circle
                                : u.state == DownloadUnitState.failed
                                    ? Icons.error_outline
                                    : u.state == DownloadUnitState.active
                                        ? Icons.downloading
                                        : Icons.schedule,
                            size: 18,
                            color: u.isDone ? kPrimary : kMuted,
                          ),
                          title: Text(u.label,
                              style: const TextStyle(fontSize: 13)),
                          trailing: Text(
                            u.isDone
                                ? tr('${numStr(u.count)}টি ✓', '${u.count} ✓')
                                : u.state == DownloadUnitState.failed
                                    ? u.lastError
                                    : u.count > 0
                                        ? '${numStr(u.doneQuestions)}/${numStr(u.count)}'
                                        : '',
                            style: TextStyle(color: kMuted, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Author edit mode: top bar-এর pencil icon tap করলে প্রতি প্রশ্নে
/// pencil (edit) দেখায়, আবার tap করলে লুকায়। Default বন্ধ —
/// প্রশ্নের page পরিষ্কার থাকে। শুধু author-এর জন্য।
final ValueNotifier<bool> authorEditMode = ValueNotifier<bool>(false);

Widget authorEditToggleButton(BuildContext context) {
  return AnimatedBuilder(
    animation: AuthController.instance,
    builder: (BuildContext context, Widget? child) => AuthController
            .instance.isAuthor
        ? ValueListenableBuilder<bool>(
            valueListenable: authorEditMode,
            builder: (BuildContext context, bool on, Widget? child) =>
                IconButton(
              tooltip: on
                  ? tr('Edit বন্ধ করো', 'Turn edit off')
                  : tr('পরিচালনা: edit চালু করো', 'Management: turn edit on'),
              icon: Icon(
                on ? Icons.edit : Icons.edit_outlined,
                color: on ? kAmber : null,
              ),
              onPressed: () => authorEditMode.value = !on,
            ),
          )
        : const SizedBox.shrink(),
  );
}

/// নতুন প্রশ্ন আনার বাটন: শুধু refresh চিহ্ন নয়, ছোট সুন্দর
/// লেখাসহ pill — দেখলেই বোঝা যায় এতে নতুন প্রশ্ন আসবে।
Widget reloadNewQuestionsButton({
  required bool syncing,
  required VoidCallback? onPressed,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: FilledButton.tonalIcon(
      onPressed: syncing ? null : onPressed,
      icon: syncing
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.refresh, size: 18),
      label: Text(syncing
          ? tr('আসছে…', 'Loading…')
          : tr('নতুন প্রশ্ন আনো', 'New questions')),
      style: FilledButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: kOnPrimary,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
      ),
    ),
  );
}

/// Top bar থেকে মোড বদল: White → Dark → AMOLED → White।
/// Settings-এ না গিয়েই বিষয়/অধ্যায়ের ভেতর থেকে বদলানো যায়।
Widget themeModeTopButton() {
  return AnimatedBuilder(
    animation: Store.instance,
    builder: (BuildContext context, Widget? child) {
      final String mode = Store.instance.themeName;
      final (IconData icon, String label, String next) = switch (mode) {
        'dark' => (Icons.dark_mode, 'Dark', 'amoled'),
        'amoled' => (Icons.nightlight_round, 'AMOLED', 'white'),
        _ => (Icons.light_mode, 'White', 'dark'),
      };
      return IconButton(
        tooltip:
            tr('মোড: $label — tap করে বদলাও', 'Mode: $label — tap to change'),
        icon: Icon(icon),
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        onPressed: () => Store.instance.setTheme(next),
      );
    },
  );
}

// fontSizeTopButton এখন i18n.dart-এ (সব screen-এর top bar-এ
// একই font control, akter ২০২৬-১২-২৬)।

/// প্রথমবার বিষয়/অধ্যায় খুললে download হচ্ছে দেখায় (spinner +
/// কত প্রশ্ন এসেছে), শেষ হলে প্রশ্ন খোলে। Cache থাকলে এটা আসে না,
/// সঙ্গে সঙ্গে offline খোলে। Download চলার সময় UI আটকায় না।
Future<bool> showPackDownloading(
    BuildContext context, Future<int> job, String title,
    {Future<int> Function()? retry}) async {
  bool done = false;
  Object? jobError;
  unawaited(job.then((_) {}, onError: (Object e) {
    jobError = e;
  }));
  BuildContext? dialogCtx;
  unawaited(job.whenComplete(() {
    done = true;
    // শুধু dialog-টাই এখনো উপরে থাকলে pop — Back চেপে dialog
    // সরিয়ে থাকলে ভুল screen pop হবে না।
    final BuildContext? dc = dialogCtx;
    if (dc != null && dc.mounted && (ModalRoute.of(dc)?.isCurrent ?? false)) {
      Navigator.of(dc).pop();
    }
  }));
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext c) {
      dialogCtx = c;
      // Race (2026-12-28-bv): cached job dialog ওঠার আগেই
      // শেষ হলে whenComplete pop মিস হতো, dialog checkbox
      // আটকে রাখত নীরবে। Done থাকলে সঙ্গে সঙ্গে বন্ধ।
      if (done) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (c.mounted && (ModalRoute.of(c)?.isCurrent ?? false)) {
            Navigator.of(c).pop();
          }
        });
      }
      return PopScope(
        canPop: false,
        child: AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(tr('download হচ্ছে…', 'Downloading…'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(title, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              ValueListenableBuilder<(int, int)>(
                valueListenable: AuthController.instance.packProgress,
                builder: (BuildContext c, (int, int) pr, Widget? _) {
                  final int pct =
                      pr.$2 > 0 ? (pr.$1 * 100 ~/ pr.$2).clamp(0, 100) : 0;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (pr.$2 > 0) ...<Widget>[
                        LinearProgressIndicator(value: pct / 100, minHeight: 8),
                        const SizedBox(height: 8),
                        Text(
                          tr('${numStr(pct)}% · ${numStr(pr.$1)}/${numStr(pr.$2)}টি প্রশ্ন',
                              '$pct% · ${pr.$1}/${pr.$2} questions'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ] else
                        Text(
                          pr.$1 > 0
                              ? tr('${numStr(pr.$1)}টি প্রশ্ন এসেছে',
                                  '${pr.$1} questions downloaded')
                              : tr('প্রথমবারই download হবে, পরে offline চলবে',
                                  'First time only, then it works offline'),
                          style: TextStyle(color: kMuted, fontSize: 12.5),
                          textAlign: TextAlign.center,
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
  if (!done) {
    try {
      await job.timeout(const Duration(seconds: 180));
    } catch (e) {
      jobError ??= e;
    }
  }
  if (jobError == null) return true;
  // Download সত্যিই fail: চুপচাপ ফাঁকা screen নয় — plain
  // Bengali বার্তা + আবার চেষ্টা (raw error কখনো নয়)।
  if (!context.mounted) return false;
  final String kind = jobError is PackDownloadException
      ? (jobError! as PackDownloadException).kind
      : 'network';
  final bool? again = await showDialog<bool>(
    context: context,
    builder: (BuildContext c) => AlertDialog(
      icon: Icon(Icons.cloud_off_outlined, size: 34, color: kAmber),
      title: Text(tr('প্রশ্ন download হয়নি', 'Questions not downloaded')),
      content: Text(kind == 'session'
          ? tr(
              'লগইন session-এর সমস্যায় সার্ভার প্রশ্ন দেয়নি। ইন্টারনেট চালু আছে কিনা দেখে আবার চেষ্টা করো। আবার চেষ্টা করলেই session নিজে ঠিক হয়ে যাবে।',
              'The server did not send questions because of a login session problem. Check your internet and try again. Retrying will refresh the session automatically.')
          : tr(
              'সার্ভার থেকে প্রশ্ন নামেনি — সার্ভার ধীর বা ইন্টারনেটের সমস্যা হতে পারে। আবার চেষ্টা করলে অধ্যায় ধরে ধরে নামবে।',
              'Questions did not download — the server may be slow or the connection weak. Trying again downloads chapter by chapter.')),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: Text(tr('বন্ধ করো', 'Close')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(c).pop(true),
          icon: const Icon(Icons.refresh),
          label: Text(tr('আবার চেষ্টা করো', 'Try again')),
        ),
      ],
    ),
  );
  if (again == true && retry != null && context.mounted) {
    return showPackDownloading(context, retry(), title, retry: retry);
  }
  return false;
}

/// সূত্র/Passage pack download popup: আসল percent (byte
/// হিসেবে), শেষ হলে popup বন্ধ হয়ে ভিতরে ঢোকে। Server
/// মোট size না জানালে ভুয়া percent নয় — কত KB এসেছে
/// সেটাই দেখায়। Cache থাকলে এটা ডাকাই হয় না।
Future<T> showFilePackDownloading<T>(
  BuildContext context,
  String title,
  Future<T> Function(PackDownloadProgress onProgress) job,
) async {
  final ValueNotifier<(int, int?)> progress =
      ValueNotifier<(int, int?)>((0, null));
  bool done = false;
  BuildContext? dialogCtx;
  final Future<T> future = job((int received, int? total) {
    progress.value = (received, total);
  });
  unawaited(future.then((_) {}, onError: (_) {}).whenComplete(() {
    done = true;
    final BuildContext? dc = dialogCtx;
    if (dc != null && dc.mounted && (ModalRoute.of(dc)?.isCurrent ?? false)) {
      Navigator.of(dc).pop();
    }
  }));
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext c) {
      dialogCtx = c;
      // Race (2026-12-28-bv): cached job dialog ওঠার আগেই
      // শেষ হলে whenComplete pop মিস হতো, dialog checkbox
      // আটকে রাখত নীরবে। Done থাকলে সঙ্গে সঙ্গে বন্ধ।
      if (done) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (c.mounted && (ModalRoute.of(c)?.isCurrent ?? false)) {
            Navigator.of(c).pop();
          }
        });
      }
      return PopScope(
        canPop: false,
        child: AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(tr('download হচ্ছে…', 'Downloading…'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(title, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              ValueListenableBuilder<(int, int?)>(
                valueListenable: progress,
                builder: (BuildContext c, (int, int?) pr, Widget? _) {
                  final int? pct = packDownloadPercent(pr.$1, pr.$2);
                  final int kb = (pr.$1 / 1024).ceil();
                  final int? totalKb =
                      pr.$2 == null ? null : (pr.$2! / 1024).ceil();
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      LinearProgressIndicator(
                          value: pct == null ? null : pct / 100, minHeight: 8),
                      const SizedBox(height: 8),
                      Text(
                        pct != null
                            ? tr(
                                '${numStr(pct)}% · ${numStr(kb)}/${numStr(totalKb!)} KB',
                                '$pct% · $kb/$totalKb KB')
                            : kb > 0
                                ? tr('${numStr(kb)} KB এসেছে',
                                    '$kb KB downloaded')
                                : tr('প্রথমবারই download হবে, পরে offline চলবে',
                                    'First time only, then it works offline'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  ));
  try {
    return await future;
  } finally {
    if (!done) {
      final BuildContext? dc = dialogCtx;
      if (dc != null && dc.mounted && (ModalRoute.of(dc)?.isCurrent ?? false)) {
        Navigator.of(dc).pop();
      }
    }
    // Dialog pop animation শেষ হওয়ার আগে dispose করলে
    // builder disposed notifier ছুঁয়ে generic error ছোড়ে।
    Future<void>.delayed(const Duration(milliseconds: 600), progress.dispose);
  }
}

/// Download না থাকলে 'প্রশ্ন নেই' বলা যাবে না — database-এ
/// প্রশ্ন থাকতেই পারে, শুধু এই ফোনে নামানো হয়নি।
String emptyChapterLabel(bool downloaded) => downloaded
    ? tr('প্রশ্ন নেই', 'No questions')
    : tr('খুললেই প্রশ্ন আসবে', 'Tap to see questions');

/// খালি তালিকার জায়গা: plain বার্তা + আবার চেষ্টা।
/// বিষয় ধরে download বাটন নেই (akter, ২০২৬-১২-২২):
/// প্রশ্ন database থেকে পেজ ধরে আসে, download শুধু অধ্যায় ধরে
/// প্রশ্নের তালিকার ওপরে।
Widget emptyQuestionsView(
  BuildContext context, {
  required int classNo,
  required String division,
  required String subject,
  required String downloadedMessage,
  VoidCallback? onRetry,
}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.inbox_outlined, size: 40, color: kMuted),
          const SizedBox(height: 10),
          Text(
            downloadedMessage,
            textAlign: TextAlign.center,
            style: TextStyle(color: kMuted, height: 1.5),
          ),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(tr('আবার চেষ্টা করো', 'Try again')),
            ),
          ],
        ],
      ),
    ),
  );
}

/// প্রশ্নপত্র PDF download (web-এ download, mobile-এ share/save)।
Future<void> downloadPaper(
  BuildContext context, {
  required String title,
  required List<Question> questions,
  bool includeAnswers = false,
  bool answerKeyOnly = false,
  bool printMode = false,
  bool omr = false,
  String setLabel = '',
  Map<String, String>? headerOverride,
  PaperFormat? formatOverride,
}) async {
  // আগের download কোনো কারণে ঝুলে গেলে এই guard চিরকাল
  // true থেকে সব PDF tap চুপচাপ গিলে ফেলত (akter,
  // ২০২৬-১২-২৬)। ৯০ সেকেন্ডের বেশি পুরনো হলে guard ছেড়ে
  // নতুন download শুরু হবে।
  if (_paperDownloadBusy &&
      DateTime.now().difference(_paperDownloadStarted).inSeconds < 90) {
    return;
  }
  _paperDownloadBusy = true;
  _paperDownloadStarted = DateTime.now();
  try {
    await _downloadPaperInner(context,
        title: title,
        questions: questions,
        includeAnswers: includeAnswers,
        answerKeyOnly: answerKeyOnly,
        printMode: printMode,
        omr: omr,
        setLabel: setLabel,
        headerOverride: headerOverride,
        formatOverride: formatOverride);
  } finally {
    _paperDownloadBusy = false;
  }
}

bool _paperDownloadBusy = false;
DateTime _paperDownloadStarted = DateTime.fromMillisecondsSinceEpoch(0);
bool _duplicateBusy = false;

Future<void> _downloadPaperInner(
  BuildContext context, {
  required String title,
  required List<Question> questions,
  bool includeAnswers = false,
  bool answerKeyOnly = false,
  bool printMode = false,
  bool omr = false,
  String setLabel = '',
  Map<String, String>? headerOverride,
  PaperFormat? formatOverride,
}) async {
  if (questions.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('কোনো প্রশ্ন নেই', 'No questions'))));
    }
    return;
  }
  // উত্তরমালা/উত্তরসহ PDF-এর আগে CQ উত্তর file storage pack
  // থেকে বসিয়ে নাও — preview খোলার আগেই download চাপলেও
  // উত্তর ফাঁকা থাকবে না।
  if (answerKeyOnly || includeAnswers) {
    try {
      await fillCqAnswersFromPack(questions)
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      // উত্তর pack ধীর/আটকে গেলে PDF আটকাবে না — যা উত্তর
      // আছে তা দিয়েই এগোবে।
    }
  }
  if (answerKeyOnly && questions.every((Question q) => q.answer.isEmpty)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'কোনো প্রশ্নেরই উত্তর নেই — উত্তরমালা বানানো যাবে না',
              'No question has an answer — cannot make an answer key'))));
    }
    return;
  }
  if (answerKeyOnly) {
    final int missing =
        questions.where((Question q) => q.answer.isEmpty).length;
    if (missing > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'সতর্কতা: ${numStr(missing)}টি প্রশ্নের উত্তর নেই — উত্তরমালায় সেগুলো থাকবে না',
              'Warning: $missing questions have no answer — they will be missing from the answer key'))));
    }
  }
  try {
    await downloadPaperPdf(
      context,
      title: title,
      questions: questions,
      includeAnswers: includeAnswers,
      answerKeyOnly: answerKeyOnly,
      printMode: printMode,
      omr: omr,
      setLabel: setLabel,
      headerOverride: headerOverride,
      formatOverride: formatOverride,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('PDF বানানো যায়নি — আবার চেষ্টা করো',
              'Could not make the PDF — please try again'))));
    }
  }
}

Widget tagChip(String text, {bool amber = false}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: amber ? kAmberSoft : kBg,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: amber ? kAmber : kBorder),
    ),
    child: Text(text, style: TextStyle(fontSize: 11, color: kPrimary)),
  );
}

/// ---------- উপ-অধ্যায় chip filter (সব screen-এ একই) ----------
/// অধ্যায় বাছা থাকলে আর ওই অধ্যায়ে উপ-অধ্যায় থাকলেই (taxonomy
/// বা প্রশ্নের tag থেকে) chip আসে; নাহলে কিছুই দেখায় না।
/// সব উপ-অধ্যায় = untaggedসহ সব, ৮.১/৮.২ = শুধু ওই tag,
/// সাধারণ = শুধু untagged। সাধারণ chip সবসময় থাকে যখন
/// উপ-অধ্যায় আছে: server-এ untagged আছে কিনা local cache
/// দেখে নিশ্চিত হওয়া যায় না (download আংশিক হতে পারে)।
class SubChapterChips extends StatelessWidget {
  const SubChapterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.showTitle = true,
    this.compact = false,
  });

  /// Canonical মানের তালিকা (যেমন ['8.1', '8.2'])।
  final List<String> options;

  /// '' = সব, kSubChapterGeneral = সাধারণ, নাহলে নির্দিষ্ট মান।
  final String selected;
  final ValueChanged<String> onSelected;
  final bool showTitle;

  /// প্রশ্নের তালিকার ওপরে ছোট chip (akter, ২০২৬-১২-২৪);
  /// filter panel-এ আগের বড় আকারই থাকবে।
  final bool compact;

  @override
  Widget build(BuildContext context) {
    // বাছা মান তালিকায় না থাকলেও chip থাকবে (taxonomy বদলালে
    // বাছাইটা হারিয়ে/ভুল দেখাবে না)।
    final List<String> effective = mergeSubChapterOptions(
        options,
        selected.isEmpty || selected == kSubChapterGeneral
            ? const <String>[]
            : <String>[selected]);
    if (effective.isEmpty) return const SizedBox.shrink();
    Widget chip(String label, String value) {
      final bool on = selected == value;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        selectedColor: kPrimary,
        labelStyle: TextStyle(
            color: on ? kOnPrimary : kPrimary, fontSize: compact ? 12 : null),
        backgroundColor: kSurface,
        side: BorderSide(color: kBorder),
        visualDensity: compact ? VisualDensity.compact : null,
        materialTapTargetSize:
            compact ? MaterialTapTargetSize.shrinkWrap : null,
        labelPadding:
            compact ? const EdgeInsets.symmetric(horizontal: 4) : null,
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
            : null,
        onSelected: (_) => onSelected(value),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (showTitle) SectionTitle(tr('উপ-অধ্যায়', 'Sub-chapter')),
        Wrap(
          spacing: compact ? 5 : 6,
          runSpacing: compact ? 5 : 6,
          children: <Widget>[
            chip(tr('সব উপ-অধ্যায়', 'All sub-chapters'), ''),
            for (final String v in effective)
              chip(subChapterLabel(v, english: isEn), v),
            chip(tr('সাধারণ', 'General'), kSubChapterGeneral),
          ],
        ),
      ],
    );
  }
}

/// সংখ্যা টাইপের লেখা -> মান: বাংলা সংখ্যাও চলবে ('২৫' -> 25),
/// অন্য অক্ষর বাদ, min/max-এ clamp। ফাঁকা/সংখ্যা-ছাড়া হলে
/// null (আগের মানই থাকবে)।
int? parseCountInput(String raw, {required int min, required int max}) {
  const Map<String, String> bn = <String, String>{
    '০': '0',
    '১': '1',
    '২': '2',
    '৩': '3',
    '৪': '4',
    '৫': '5',
    '৬': '6',
    '৭': '7',
    '৮': '8',
    '৯': '9',
  };
  String t = raw.trim();
  bn.forEach((String k, String v) => t = t.replaceAll(k, v));
  t = t.replaceAll(RegExp(r'[^0-9]'), '');
  if (t.isEmpty) return null;
  final int? n = int.tryParse(t);
  if (n == null) return null;
  return n.clamp(min, max);
}

/// সংখ্যা বাছাই: − / + বাটন আগের মতোই, মাঝের সংখ্যায় tap
/// করলে numeric keyboard-এ সরাসরি টাইপ (বাংলা সংখ্যাও চলবে)।
/// −/+ চেপে ধরে রাখলে (long-press) ছাড়া পর্যন্ত বাড়তে/
/// কমতে থাকে, min-এর নিচে (Auto count-এ ০) / max-এর ওপরে
/// যাবে না। Auto/Live Exam/Self Test-এর count ও সময়ে একই।
class NumericStepper extends StatefulWidget {
  const NumericStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.unit = '',
    this.fontSize = 16,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final String unit;
  final double fontSize;

  @override
  State<NumericStepper> createState() => _NumericStepperState();
}

class _NumericStepperState extends State<NumericStepper> {
  bool _editing = false;
  final TextEditingController _ctl = TextEditingController();
  final FocusNode _focus = FocusNode();
  Timer? _repeatTimer;
  int _repeatCount = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) _commit();
    });
  }

  @override
  void dispose() {
    _repeatTimer?.cancel();
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _set(int v) {
    final int clamped = v.clamp(widget.min, widget.max);
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  void _startRepeat(int direction) {
    _repeatTimer?.cancel();
    _repeatCount = 0;
    // চেপে ধরে রাখলে ধীরে শুরু, তারপর দ্রুত — ছাড়লেই থামে,
    // min/max পেরিয়ে যাবে না (_set clamp করে)।
    _repeatTimer = Timer.periodic(const Duration(milliseconds: 90), (_) {
      _repeatCount++;
      final int step = _repeatCount > 10 ? 5 : 1;
      final int next = widget.value + direction * step;
      if ((direction < 0 && widget.value <= widget.min) ||
          (direction > 0 && widget.value >= widget.max)) {
        _stopRepeat();
        return;
      }
      _set(next);
    });
  }

  void _stopRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  void _beginEdit() {
    _ctl.text = '${widget.value}';
    _ctl.selection =
        TextSelection(baseOffset: 0, extentOffset: _ctl.text.length);
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _commit() {
    if (!_editing) return;
    final int? parsed =
        parseCountInput(_ctl.text, min: widget.min, max: widget.max);
    setState(() => _editing = false);
    if (parsed != null) _set(parsed);
  }

  Widget _stepButton(IconData icon, int direction, String tooltip) {
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _set(widget.value + direction),
        onLongPressStart: (_) => _startRepeat(direction),
        onLongPressEnd: (_) => _stopRepeat(),
        onLongPressCancel: _stopRepeat,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: kPrimary, size: 26),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _stepButton(Icons.remove_circle_outline, -1, tr('কমাও', 'Decrease')),
        if (_editing)
          SizedBox(
            width: 72,
            child: TextField(
              controller: _ctl,
              focusNode: _focus,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              textAlign: TextAlign.center,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯]')),
              ],
              style: TextStyle(
                  fontSize: widget.fontSize, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              ),
              onSubmitted: (_) => _commit(),
              onTapOutside: (_) => _commit(),
            ),
          )
        else
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _beginEdit,
            child: Container(
              constraints: const BoxConstraints(minWidth: 56),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kBorder),
              ),
              child: Text(
                widget.unit.isEmpty
                    ? numStr(widget.value)
                    : '${numStr(widget.value)} ${widget.unit}',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: widget.fontSize,
                    fontWeight: FontWeight.w800,
                    color: kInk),
              ),
            ),
          ),
        _stepButton(Icons.add_circle_outline, 1, tr('বাড়াও', 'Increase')),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: kPrimary,
        ),
      ),
    );
  }
}

/// বিষয় অনুযায়ী রঙিন আইকন টাইল (daricomma ধাঁচে, Examelia রঙে)।
(IconData, Color) subjectIcon(String subject) {
  // ১ম / ২য় পত্র আর English Version — ছবি দেখেই কোন বই বোঝা যাবে।
  if (subject.contains('বাংলা ২য়') || subject.contains('Bangla 2nd'))
    return (
      Icons.spellcheck,
      modeColor(const Color(0xFFA96A4B), const Color(0xFFE2B49B))
    );
  if (subject.contains('বাংলা ১ম') || subject.contains('Bangla 1st'))
    return (
      Icons.menu_book,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('English 2nd'))
    return (
      Icons.abc,
      modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4))
    );
  if (subject.contains('English 1st'))
    return (
      Icons.translate,
      modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4))
    );
  if (subject.contains('Higher Mathematics') || subject.contains('Higher Math'))
    return (
      Icons.functions,
      modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
    );
  if (subject.contains('Physics'))
    return (
      Icons.bolt,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('Chemistry'))
    return (
      Icons.science,
      modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8))
    );
  if (subject.contains('Biology'))
    return (
      Icons.eco,
      modeColor(const Color(0xFF527544), const Color(0xFFB9D9B4))
    );
  if (subject.contains('Mathematics') || subject.contains('Math'))
    return (
      Icons.calculate,
      modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
    );
  if (subject.contains('ICT') ||
      subject.contains('Information and Communication'))
    return (
      Icons.computer,
      modeColor(const Color(0xFF5B6B9A), const Color(0xFFB8C4E8))
    );
  if (subject.contains('Bangla'))
    return (
      Icons.menu_book,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('Accounting'))
    return (
      Icons.receipt_long,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('Finance'))
    return (
      Icons.payments,
      modeColor(const Color(0xFF2F7D68), const Color(0xFF8FE3CF))
    );
  if (subject.contains('Economics'))
    return (
      Icons.trending_up,
      modeColor(const Color(0xFF5F7A45), const Color(0xFFC4DDB0))
    );
  if (subject.contains('Geography'))
    return (
      Icons.public,
      modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4))
    );
  if (subject.contains('History'))
    return (
      Icons.account_balance,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('Agriculture'))
    return (
      Icons.agriculture,
      modeColor(const Color(0xFF5F7A45), const Color(0xFFC4DDB0))
    );
  if (subject.contains('উচ্চতর গণিত'))
    return (
      Icons.functions,
      modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
    );
  if (subject.contains('পরিসংখ্যান'))
    return (
      Icons.bar_chart,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('মনোবিজ্ঞান'))
    return (
      Icons.psychology_alt,
      modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8))
    );
  if (subject.contains('বিপণন'))
    return (
      Icons.campaign,
      modeColor(const Color(0xFFA96A4B), const Color(0xFFE2B49B))
    );
  if (subject.contains('আরবি'))
    return (
      Icons.language,
      modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
    );
  if (subject.contains('পালি') || subject.contains('সংস্কৃত'))
    return (
      Icons.temple_buddhist,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('হিন্দু'))
    return (
      Icons.temple_hindu,
      modeColor(const Color(0xFFA96A4B), const Color(0xFFE2B49B))
    );
  if (subject.contains('বৌদ্ধ'))
    return (
      Icons.temple_buddhist,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('খ্রিস্ট') || subject.contains('খ্রিষ্ট'))
    return (
      Icons.church,
      modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4))
    );
  if (subject.contains('গার্হস্থ্য'))
    return (
      Icons.home,
      modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8))
    );
  if (subject.contains('চারু'))
    return (
      Icons.palette,
      modeColor(const Color(0xFF7A5B8A), const Color(0xFFD8BFE3))
    );
  if (subject.contains('শারীরিক'))
    return (
      Icons.sports_soccer,
      modeColor(const Color(0xFF527544), const Color(0xFFB9D9B4))
    );
  if (subject.contains('ক্যারিয়ার') || subject.contains('কর্ম'))
    return (
      Icons.work,
      modeColor(const Color(0xFF5A6B72), const Color(0xFFB9C8CC))
    );
  if (subject.contains('সংগীত') || subject.contains('সঙ্গীত'))
    return (
      Icons.music_note,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('পরিবেশ'))
    return (
      Icons.nature,
      modeColor(const Color(0xFF5F7A45), const Color(0xFFC4DDB0))
    );
  if (subject.contains('সাধারণ জ্ঞান'))
    return (
      Icons.lightbulb,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('গণিত'))
    return (
      Icons.calculate,
      modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
    );
  if (subject.contains('বাংলা'))
    return (
      Icons.menu_book,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('English'))
    return (
      Icons.translate,
      modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4))
    );
  if (subject.contains('পদার্থ'))
    return (
      Icons.bolt,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('রসায়ন'))
    return (
      Icons.science,
      modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8))
    );
  if (subject.contains('জীব'))
    return (
      Icons.eco,
      modeColor(const Color(0xFF527544), const Color(0xFFB9D9B4))
    );
  if (subject.contains('বিজ্ঞান'))
    return (
      Icons.biotech,
      modeColor(const Color(0xFF2E7D8C), const Color(0xFF9FD2E4))
    );
  if (subject.contains('তথ্য'))
    return (
      Icons.computer,
      modeColor(const Color(0xFF5B6B9A), const Color(0xFFB8C4E8))
    );
  if (subject.contains('ধর্ম') || subject.contains('ইসলাম')) {
    return (
      Icons.mosque,
      modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
    );
  }
  if (subject.contains('ইতিহাস'))
    return (
      Icons.account_balance,
      modeColor(const Color(0xFF8A6D2F), const Color(0xFFE3C98D))
    );
  if (subject.contains('ভূগোল'))
    return (
      Icons.public,
      modeColor(const Color(0xFF326B86), const Color(0xFF9FD2E4))
    );
  if (subject.contains('পৌরনীতি'))
    return (
      Icons.gavel,
      modeColor(const Color(0xFF5A6B72), const Color(0xFFB9C8CC))
    );
  if (subject.contains('অর্থনীতি'))
    return (
      Icons.trending_up,
      modeColor(const Color(0xFF5F7A45), const Color(0xFFC4DDB0))
    );
  if (subject.contains('হিসাব'))
    return (
      Icons.receipt_long,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('ফিন্যান্স'))
    return (
      Icons.payments,
      modeColor(const Color(0xFF2F7D68), const Color(0xFF8FE3CF))
    );
  if (subject.contains('ব্যবসায়') || subject.contains('উৎপাদন')) {
    return (
      Icons.storefront,
      modeColor(const Color(0xFFA96A4B), const Color(0xFFE2B49B))
    );
  }
  if (subject.contains('কৃষি'))
    return (
      Icons.agriculture,
      modeColor(const Color(0xFF5F7A45), const Color(0xFFC4DDB0))
    );
  if (subject.contains('বাংলাদেশ'))
    return (
      Icons.flag,
      modeColor(const Color(0xFF527544), const Color(0xFFB9D9B4))
    );
  if (subject.contains('যুক্তিবিদ্যা'))
    return (
      Icons.psychology,
      modeColor(const Color(0xFF6E6390), const Color(0xFFC4B8E8))
    );
  if (subject.contains('সমাজ'))
    return (
      Icons.groups,
      modeColor(const Color(0xFF7A5B8A), const Color(0xFFD8BFE3))
    );
  return (
    Icons.auto_stories,
    modeColor(const Color(0xFF14705D), const Color(0xFF7FE0CA))
  );
}

/// ভেতরের প্রতিটা screen-এর বাঁয়ে দৃশ্যমান back button (web + mobile)।
/// এক ধাপ করে আগের screen/function-এ ফেরে।
Widget exameliaBackButton(BuildContext context) {
  return IconButton(
    tooltip: tr('পেছনে', 'Back'),
    icon: const Icon(Icons.arrow_back),
    onPressed: () {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    },
  );
}

/// বিষয়ের খুব ছোট icon (daricomma ধাঁচে ছোট icon + নামের row;
/// বড় বইয়ের ছবি নেই — akter, ২০২৬-১২-২০)। হালকা, offline
/// সঙ্গে সঙ্গে আসে, কোনো ছবি-decode নেই।
Widget subjectTile(String subject, {double size = 36}) {
  final (IconData icon, Color color) = subjectIcon(subject);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(icon, color: color, size: size * 0.58),
  );
}

/// ছোট icon + নাম + সংখ্যা — বিষয়/অধ্যায় বাছাইয়ের একটাই row ধরন।
Widget subjectRow({
  required String subject,
  required String title,
  required String subtitle,
  required VoidCallback? onTap,
  Widget? trailing,
}) {
  return Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      leading: subjectTile(subject, size: 36),
      title: Text(title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontWeight: FontWeight.w800, color: kInk, fontSize: 15)),
      subtitle: Text(subtitle, style: TextStyle(color: kMuted, fontSize: 12.5)),
      trailing: trailing ?? Icon(Icons.chevron_right, color: kMuted, size: 20),
      onTap: onTap,
    ),
  );
}

IconData divisionIcon(String division) {
  if (division == 'বিজ্ঞান') return Icons.science;
  if (division == 'মানবিক') return Icons.palette;
  if (division == 'ব্যবসায় শিক্ষা') return Icons.storefront;
  return Icons.auto_stories;
}

/// সুন্দর ক্লাস tile: প্রতি row-তে ৩টা, শেষ row-তে HSC বামে,
/// Admission মাঝখানে। Web-এ tile বেশি বড় হয় না (সর্বোচ্চ প্রস্থ বাঁধা)।
Widget classTilesGrid({
  required void Function(int classNo) onTap,
  int? selected,
  Map<int, int>? counts,
}) {
  final List<List<Color>> gradients = kDarkMode
      ? const <List<Color>>[
          <Color>[Color(0xFF17443D), Color(0xFF12332F)],
          <Color>[Color(0xFF183746), Color(0xFF142B32)],
          <Color>[Color(0xFF243A2C), Color(0xFF1B2E24)],
          <Color>[Color(0xFF3B3320), Color(0xFF2E2819)],
        ]
      : const <List<Color>>[
          <Color>[Color(0xFFDFF2EA), Color(0xFFCBE9DD)],
          <Color>[Color(0xFFE2EFF6), Color(0xFFD2E6F0)],
          <Color>[Color(0xFFE7F1DF), Color(0xFFDCEBD2)],
          <Color>[Color(0xFFF3EAD3), Color(0xFFEBDFC2)],
        ];
  String subtitle(int c) {
    if (c == 9) return tr('নবম-দশম', 'Class 9-10');
    if (c == 11) return tr('একাদশ-দ্বাদশ', 'Class 11-12');
    if (c == 13) return tr('ভর্তি পরীক্ষা', 'Admission test');
    return classLabel(c);
  }

  return LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final double maxW = box.maxWidth > 560 ? 560 : box.maxWidth;
      final double tileW = (maxW - 20) / 3;
      final double tileH = tileW * 0.92;
      Widget tile(int i) {
        final int c = classOptions[i];
        final bool on = selected == c;
        final bool adm = c == 13;
        final int count = counts?[c] ?? 0;
        return SizedBox(
          width: tileW,
          height: tileH,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onTap(c),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: adm
                      ? (kDarkMode
                          ? const <Color>[Color(0xFF17443D), Color(0xFF0D2027)]
                          : const <Color>[Color(0xFF2F9D86), Color(0xFF1F8271)])
                      : gradients[i % gradients.length],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: on ? kPrimary : (adm ? kAmber : kBorder),
                  width: on ? 3 : 2,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                      color: Color(0x2E000000),
                      blurRadius: 10,
                      offset: Offset(0, 4)),
                ],
              ),
              child: Stack(
                children: <Widget>[
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              classShortLabel(c),
                              style: TextStyle(
                                fontSize: adm ? 19 : 27,
                                fontWeight: FontWeight.w900,
                                color: adm && !kDarkMode ? Colors.white : kInk,
                                height: 1.1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              count > 0
                                  ? '${subtitle(c)} · ${numStr(count)}'
                                  : subtitle(c),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: adm && !kDarkMode
                                      ? Colors.white
                                      : kMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (on)
                    Positioned(
                      top: 6,
                      right: 6,
                      child:
                          Icon(Icons.check_circle, color: kPrimary, size: 20),
                    ),
                ],
              ),
            ),
          ),
        );
      }

      final List<Widget> rows = <Widget>[];
      for (int r = 0; r < classOptions.length; r += 3) {
        final List<Widget> cells = <Widget>[];
        for (int k = 0; k < 3; k++) {
          if (k > 0) cells.add(const SizedBox(width: 10));
          cells.add(r + k < classOptions.length
              ? tile(r + k)
              : SizedBox(width: tileW, height: tileH));
        }
        if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
        rows.add(Row(children: cells));
      }
      return Center(
        child: SizedBox(
          width: maxW,
          child: Column(children: rows),
        ),
      );
    },
  );
}

/// Filter-first cascade (সব জায়গায় একই): ক্লাস + বিভাগ।
/// SSC/HSC/Admission section-এ ক্লাস আর বিভাগ/গ্রুপ দুটোই
/// প্রথম render থেকেই একসঙ্গে দেখায়, যেকোনো 순서ে বাছা যায় —
/// ক্লাস বাছার পর বিভাগ box আসা/লোড হওয়ার ধাপ নেই
/// (akter, ২০২৬-১২-২৫)। Class 1–8-এ বিভাগ লাগে না।
/// Class box/icon নেই; filter area পুরো সাদা, cool colour শুধু
/// ওপরের app bar আর নিচের navigation-এ। বাছতে বাছতেই ওই
/// ক্লাসের প্রশ্ন background-এ লোড হতে থাকে (prefetch)।
class FilterCascade extends StatefulWidget {
  const FilterCascade({
    super.key,
    required this.onContinue,
    this.buttonText,
  });
  final void Function(int classNo, String division) onContinue;
  final String? buttonText;
  @override
  State<FilterCascade> createState() => _FilterCascadeState();
}

class _FilterCascadeState extends State<FilterCascade> {
  int? _classNo;
  String? _division;

  Widget _field({
    required String label,
    required String hint,
    required IconData icon,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
        const SizedBox(height: 6),
        child,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Section-ই ঠিক করে বিভাগ লাগবে কিনা, বাছা ক্লাস নয়:
    // senior (SSC/HSC/Admission) হলে ক্লাস বাছার আগেই বিভাগ
    // box দেখাবে। আগের section-এর বাছা ক্লাস এই section-এর
    // তালিকায় না থাকলে সেটা বাছা ধরা হবে না (dropdown-এর
    // value তালিকার বাইরে গেলে crash করত)।
    final bool senior = !homeJuniorSection.value;
    final List<int> classChoices =
        classOptions.where((int c) => senior ? c > 8 : c <= 8).toList();
    final int? classNo = classChoices.contains(_classNo) ? _classNo : null;
    final bool needsDivision = senior;
    final bool ready = classNo != null && (!needsDivision || _division != null);
    final bool white = Theme.of(context).brightness == Brightness.light;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        // Filter area সম্পূর্ণ সাদা (dark mode-এ surface)।
        color: white ? Colors.white : kSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.filter_alt_outlined, color: kPrimary, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('ফিল্টার করে প্রশ্ন বেছে নাও',
                      'Filter and pick questions'),
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900, color: kInk),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            needsDivision
                ? tr(
                    'ক্লাস আর বিভাগ যেকোনো 순서ে বাছো — শুধু ওই অংশের প্রশ্ন লোড হবে।',
                    'Choose class and division in any order — only that part loads.')
                : tr('ক্লাস বাছো — শুধু ওই ক্লাসের প্রশ্ন লোড হবে।',
                    'Choose a class — only that class loads.'),
            style: TextStyle(fontSize: 12.5, color: kMuted, height: 1.4),
          ),
          const SizedBox(height: 16),
          _field(
            label: tr('ক্লাস', 'Class'),
            hint: tr('ক্লাস বেছে নাও', 'Choose a class'),
            icon: Icons.school_outlined,
            child: DropdownButtonFormField<int>(
              // Section বদলালে field নতুন করে বসবে, আগের
              // section-এর মান আটকে থাকবে না।
              key: ValueKey<String>(
                  'filter-class-${senior ? 'senior' : 'junior'}'),
              initialValue: classNo,
              isExpanded: true,
              decoration: InputDecoration(
                hintText: tr('ক্লাস বেছে নাও', 'Choose a class'),
                prefixIcon: const Icon(Icons.school_outlined),
                filled: true,
                fillColor: white ? Colors.white : kSurface,
              ),
              items: classChoices
                  .map((int c) => DropdownMenuItem<int>(
                        value: c,
                        child: Text(classLabel(c)),
                      ))
                  .toList(),
              onChanged: (int? c) {
                if (c == null) return;
                // আগে বাছা বিভাগ মুছবে না — গ্রুপ আগে বেছেও
                // পরে ক্লাস বাছা/বদলানো যাবে।
                setState(() => _classNo = c);
                AuthController.instance
                    .prefetchClass(c, c > 8 ? (_division ?? '') : '');
              },
            ),
          ),
          if (needsDivision) ...<Widget>[
            const SizedBox(height: 14),
            _field(
              label: tr('বিভাগ / গ্রুপ', 'Division / Group'),
              hint: tr('বিভাগ বেছে নাও', 'Choose a division'),
              icon: Icons.groups_outlined,
              child: DropdownButtonFormField<String>(
                key: const ValueKey<String>('filter-division-senior'),
                initialValue: _division,
                isExpanded: true,
                decoration: InputDecoration(
                  hintText: tr('বিভাগ বেছে নাও', 'Choose a division'),
                  prefixIcon: const Icon(Icons.groups_outlined),
                  filled: true,
                  fillColor: white ? Colors.white : kSurface,
                ),
                items: divisions
                    .map((String d) => DropdownMenuItem<String>(
                          value: d,
                          child: Text(divisionLabel(d)),
                        ))
                    .toList(),
                onChanged: (String? d) {
                  if (d == null) return;
                  setState(() => _division = d);
                  // ক্লাস এখনো না বাছা থাকলেও গ্রুপ বাছা যাবে।
                  if (classNo != null) {
                    AuthController.instance.prefetchClass(classNo, d);
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: ready
                ? () => widget.onContinue(
                      classNo,
                      needsDivision ? _division! : '',
                    )
                : null,
            icon: const Icon(Icons.arrow_forward),
            label: Text(widget.buttonText ?? tr('বিষয় দেখো', 'See subjects')),
          ),
          if (!ready)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                needsDivision && classNo == null && _division == null
                    ? tr('ক্লাস ও বিভাগ বেছে নাও',
                        'Choose a class and a division')
                    : needsDivision && classNo != null
                        ? tr('এবার বিভাগ বেছে নাও', 'Now choose a division')
                        : tr('ক্লাস বেছে নাও', 'Choose a class'),
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// ক্লাস বেছে নেওয়া + (SSC/HSC হলে) বিভাগ — filter-first।
class ClassPicker extends StatelessWidget {
  const ClassPicker({
    super.key,
    required this.onContinue,
    this.buttonText,
    this.footer = const <Widget>[],
  });
  final void Function(int classNo, String division) onContinue;
  final String? buttonText;
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            FilterCascade(onContinue: onContinue, buttonText: buttonText),
            ...footer,
          ],
        ),
      ),
    );
  }
}

void openSubjects(BuildContext context, int classNo, String division,
    {bool makeMode = false, bool readMode = false, String? targetSetId}) {
  // বিষয়ের তাক খোলার আগেই ওই ক্লাসের pack লোড শুরু।
  AuthController.instance.prefetchClass(classNo, division);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SubjectScreen(
          classNo: classNo,
          division: division,
          makeMode: makeMode,
          readMode: readMode,
          targetSetId: targetSetId),
    ),
  );
}

/// Website Home থেকে APK download: সাধারণ ফোন arm64,
/// পুরনো ফোন armeabi-v7a। Fixed নামের cache এড়াতে
/// সময় query যোগ হয়।
Future<void> showAppDownload(BuildContext context) async {
  const String base =
      'https://dahivqabuhqnbxzjxzmp.supabase.co/storage/v1/object/public/examelia-apk/';
  final int t = DateTime.now().millisecondsSinceEpoch;
  final bool? oldPhone = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(tr('অ্যাপ ডাউনলোড করো', 'Download the app')),
      content: Text(tr('তোমার ফোন কোনটা? বেশিরভাগ ফোনই সাধারণ ফোন।',
          'Which phone do you have? Most phones are the normal one.')),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(tr('পুরনো ফোন', 'Old phone')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(tr('সাধারণ ফোন', 'Normal phone')),
        ),
      ],
    ),
  );
  if (oldPhone == null) return;
  openDownloadUrl(
      '$base${oldPhone ? 'app-armeabi-v7a-release.apk' : 'app-arm64-v8a-release.apk'}?t=$t');
}

/// হোমের প্রবেশ: প্র্যাকটিস / প্রশ্ন বানানো / সূত্র — বড় পরিষ্কার
/// কার্ড, normal শান্ত রঙ, কোনো নড়াচড়া animation নেই
/// (akter, ২০২৬-১২-২০: ঝলকানি রঙ আর movement বাদ)।
class ShelfHome extends StatelessWidget {
  const ShelfHome({super.key});

  Widget _bigCard({
    required String title,
    required String sub,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
    bool slim = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: kBorder),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 10,
                  offset: Offset(0, 4)),
            ],
          ),
          child: Padding(
            padding:
                EdgeInsets.fromLTRB(18, slim ? 15 : 19, 14, slim ? 15 : 19),
            child: Row(
              children: <Widget>[
                Container(
                  width: slim ? 52 : 62,
                  height: slim ? 52 : 62,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: accent.withValues(alpha: 0.22)),
                  ),
                  child: Icon(icon, color: accent, size: slim ? 28 : 33),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title,
                          style: TextStyle(
                              // akter ২০২৬-১২-২১: লেখা বেশি বড়, একটু ছোট।
                              fontSize: slim ? 18 : 21,
                              fontWeight: FontWeight.w900,
                              color: kInk,
                              height: 1.15)),
                      const SizedBox(height: 3),
                      Text(sub,
                          style: TextStyle(
                              fontSize: slim ? 13 : 14, color: kMuted)),
                    ],
                  ),
                ),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.12),
                  ),
                  child: Icon(Icons.arrow_forward_rounded,
                      color: accent, size: 21),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // দুই section box-এর layout মাপ হুবহু সমান (Row-তে Expanded +
  // নির্দিষ্ট height); selected-টা শুধু দেখতে বড়/zoomed — scale,
  // মোটা border, shadow, check badge আর বড় লেখা দিয়ে। Scale
  // layout বদলায় না, তাই tap করলে row লাফায়/overflow হয় না।
  Widget _sectionBox(String keyName, String title, Color bg, Color ink,
      bool selected, VoidCallback onTap) {
    return Semantics(
      key: ValueKey<String>(keyName),
      button: true,
      selected: selected,
      label: title,
      child: AnimatedScale(
        scale: selected ? 1.03 : 0.97,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                // Unselected হালকা ফিকে, তবু dark/AMOLED-এও
                // গাঢ় লেখা পড়া যায় এমন হালকা রঙই থাকে।
                color: selected ? bg : bg.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? ink : ink.withValues(alpha: 0.25),
                  width: selected ? 3.5 : 1.0,
                ),
                boxShadow: selected
                    ? <BoxShadow>[
                        BoxShadow(
                          color: ink.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : const <BoxShadow>[],
              ),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      // লম্বা নাম এক লাইনেই ছোট হয়ে বসে — wrap হয়ে
                      // একটা box লম্বা, আরেকটা খাটো হয় না।
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          title,
                          maxLines: 1,
                          softWrap: false,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: ink,
                            fontSize: selected ? 16 : 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: ink,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.check_rounded, color: bg, size: 14),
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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: <Widget>[
          ValueListenableBuilder<bool>(
            valueListenable: homeJuniorSection,
            builder: (BuildContext context, bool junior, Widget? child) =>
                // নির্দিষ্ট height + দুই Expanded: দুই box-এর
                // width/height সবসময় হুবহু সমান।
                SizedBox(
              height: 68,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                        child: _sectionBox(
                            'home-section-junior',
                            tr('Class 1–8', 'Class 1–8'),
                            const Color(0xFFC8F7DC),
                            const Color(0xFF134E3A),
                            junior,
                            () => homeJuniorSection.value = true)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _sectionBox(
                            'home-section-senior',
                            tr('SSC · HSC · Admission',
                                'SSC · HSC · Admission'),
                            const Color(0xFFFFE0B2),
                            const Color(0xFF6B3A00),
                            !junior,
                            () => homeJuniorSection.value = false)),
                  ]),
            ),
          ),
          const SizedBox(height: 12),
          _bigCard(
            title: tr('প্র্যাকটিস', 'Practice'),
            sub: tr('Self Test · উত্তর দেখে শেখো',
                'Self Test · learn with answers'),
            icon: Icons.timer_rounded,
            accent: kPrimary,
            onTap: () => exameliaTab.value = 2,
          ),
          const SizedBox(height: 12),
          _bigCard(
            title: tr('প্রশ্ন বানানো', 'Make questions'),
            sub: tr('সেট ও প্রশ্নপত্র তৈরি করো', 'Make sets & question papers'),
            icon: Icons.edit_note_rounded,
            accent: kAmber,
            onTap: () => exameliaTab.value = 1,
          ),
          const SizedBox(height: 12),
          _bigCard(
            title: tr('সূত্র', 'Formulas'),
            sub: tr('ডাউনলোড করে অফলাইন পড়ো', 'Download & read offline'),
            icon: Icons.functions_rounded,
            accent: kPrimary,
            slim: true,
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const FormulaHomeScreen())),
          ),
        ],
      ),
    );
  }
}

/// Home — ভরা ডিজাইন: স্বাগতম, হিসাব, বড় বাটন,
/// ক্লাস, সাম্প্রতিক সেট। ফাঁকা জায়গা নেই।
/// Home-এর হিসাব কোনটা দেখাবে (akter, ২০২৬-১২-২৪): আগে
/// ০ → ছোট → বড় হয়ে বাড়ত, কারণ server count আসার আগে
/// local cache-এর আংশিক সংখ্যা দেখাত। এখন শেষ জানা হিসাব
/// ফোনে cache থাকে, ঢুকলেই সেটাই দেখায়; fresh server
/// হিসাব এলে চুপচাপ বদলে যায়। Cache-ও নেই, fresh-ও নেই
/// (প্রথম install) হলে ০ নয়, placeholder।
/// মোট প্রশ্নের সংখ্যা speed-এ বেড়ে আসল total-এ থামে
/// (akter, ২০২৬-১২-২৪)। Fresh total পরে এলে বর্তমান
/// সংখ্যা থেকে সেটাতেই যায় — শেষ সংখ্যা সবসময় হুবহু total।
class AnimatedCountText extends StatefulWidget {
  const AnimatedCountText(this.value, {super.key, required this.style});
  final int? value;
  final TextStyle style;
  @override
  State<AnimatedCountText> createState() => _AnimatedCountTextState();
}

class _AnimatedCountTextState extends State<AnimatedCountText>
    with SingleTickerProviderStateMixin {
  // Count-up শুধু app-এ নতুন করে ঢোকার সময় একবার
  // (akter, ২০২৬-১২-২৪): scroll করে নিচে গিয়ে আবার
  // উপরে এলে ListView কার্ডটা আবার বানায় — তখন আবার
  // ০ থেকে বাড়বে না, হুবহু total-ই থাকবে। Background
  // থেকে kill করে আবার ঢুকলে (নতুন process) আবার একবার।
  static bool _sessionCountUpDone = false;

  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));
  int _from = 0;
  int _to = 0;

  @override
  void initState() {
    super.initState();
    _to = widget.value ?? 0;
    if (_sessionCountUpDone) {
      // এই session-এ একবার হয়ে গেছে — সরাসরি আসল সংখ্যা।
      _from = _to;
      _c.value = 1;
    } else if (_to > 0) {
      _c.forward();
      _c.addStatusListener((AnimationStatus st) {
        if (st == AnimationStatus.completed) {
          _sessionCountUpDone = true;
        }
      });
    }
  }

  @override
  void didUpdateWidget(AnimatedCountText old) {
    super.didUpdateWidget(old);
    final int next = widget.value ?? 0;
    if (next == _to) return;
    if (_sessionCountUpDone) {
      // Fresh total পরে এলেও আবার count-up নয় — হুবহু
      // নতুন total-টাই বসবে।
      _from = next;
      _to = next;
      _c.value = 1;
      return;
    }
    _from = _current;
    _to = next;
    _c.forward(from: 0);
  }

  int get _current {
    final double t = Curves.easeOutCubic.transform(_c.value);
    return (_from + (_to - _from) * t).round();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.value == null) return Text('…', style: widget.style);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Text(numStr(_current), style: widget.style),
    );
  }
}

int? homeCountToShow({
  required int? fresh,
  required int? cached,
  required int? localFallback,
}) {
  // Fresh 0 cached-এর বড় সংখ্যাকে হারাবে না (flip নয়)।
  if (fresh != null && fresh > 0) return fresh;
  if (cached != null && cached > 0) return cached;
  if (localFallback != null && localFallback > 0) return localFallback;
  return fresh ?? cached ?? localFallback;
}

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const String _countsCacheKey = 'examelia_home_counts_v1';
  Map<String, int> _cachedCounts =
      Map<String, int>.of(Store.instance.cachedHomeCounts);
  String _lastPersistedCounts = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadCachedCounts());
    // Home খুললে শুধু দেখে নতুন প্রশ্ন আছে কিনা; থাকলে pill,
    // না থাকলে কিছুই নয়। প্রশ্ন টানা হয় pill/pull-down-এ।
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      AuthController.instance.checkNewQuestions();
      final Map<String, dynamic>? session = await _loadLiveSession();
      final Object? data = session?['data'];
      if (mounted && data is Map && session?['endAtMs'] is num) {
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                LiveExamScreen(data: Map<String, dynamic>.from(data))));
      }
    });
  }

  Future<void> _refresh() async {
    // Pull-down refresh শুধু — কোনো banner/snackbar text নয়।
    await AuthController.instance.refreshQuestions(force: true);
  }

  Future<void> _loadCachedCounts() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_countsCacheKey);
      if (raw == null || raw.isEmpty) return;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final Map<String, int> counts = <String, int>{
        for (final MapEntry<dynamic, dynamic> e in decoded.entries)
          if (e.value is num) '${e.key}': (e.value as num).toInt(),
      };
      if (mounted && counts.isNotEmpty) {
        setState(() => _cachedCounts = counts);
      }
    } catch (_) {
      // Cache পড়া না গেলে placeholder/fresh হিসাবই চলবে।
    }
  }

  /// Fresh হিসাব এলে ফোনে রেখে দেওয়া — পরেরবার ঢুকলেই
  /// এটাই দেখাবে, ০/ছোট সংখ্যা নয়। একই হিসাব বারবার
  /// লেখা হয় না।
  void _persistCounts(Map<String, int?> fresh) {
    final Map<String, int> merged = <String, int>{
      ..._cachedCounts,
      for (final MapEntry<String, int?> e in fresh.entries)
        if (e.value != null) e.key: e.value!,
    };
    if (merged.isEmpty) return;
    final String encoded = jsonEncode(merged);
    if (encoded == _lastPersistedCounts) return;
    _lastPersistedCounts = encoded;
    _cachedCounts = merged;
    // build-এর ভেতরে file write নয় — frame-এর পরে।
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(Store.instance.saveHomeCounts(merged));
    });
  }

  void _openClass(BuildContext context, int c) {
    if (c <= 8) {
      openSubjects(context, c, '');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${classLabel(c)} · ${tr('বিভাগ বেছে নাও', 'Choose a division')}',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800, color: kPrimary),
              ),
              const SizedBox(height: 12),
              ...divisions.map(
                (String d) => Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: kSoft,
                      child: Icon(divisionIcon(d), color: kPrimary),
                    ),
                    title: Text(divisionLabel(d),
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: kInk)),
                    trailing: Icon(Icons.chevron_right, color: kMuted),
                    onTap: () {
                      Navigator.of(sheet).pop();
                      openSubjects(context, c, d);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(
          <Listenable>[Store.instance, AuthController.instance]),
      builder: (BuildContext context, Widget? child) {
        final Store store = Store.instance;
        // Count Store-এ একবার হিসাব করা; প্রতি rebuild-এ
        // ৭৫ হাজার প্রশ্ন map করে set বানানো নয়।
        final int subjectTotal = store.subjectCount;
        final int chapterTotal = store.chapterCount;
        // হিসাব: fresh server → শেষ cache → (cache load শেষ
        // হলে) local। Load চলাকালীন আংশিক local সংখ্যা
        // কখনো দেখাবে না।
        final bool cacheReady = store.cacheLoaded;
        final int? freshQuestions = AuthController.instance.serverQuestionCount;
        final int? freshSubjects = AuthController.instance.serverSubjectCount ??
            (cacheReady && subjectTotal > 0 ? subjectTotal : null);
        final int? freshChapters = AuthController.instance.serverChapterCount ??
            (cacheReady && chapterTotal > 0 ? chapterTotal : null);
        final int? freshSets = cacheReady ? store.sets.length : null;
        _persistCounts(<String, int?>{
          'questions': freshQuestions,
          'subjects': freshSubjects,
          'chapters': freshChapters,
          'sets': freshSets,
        });
        final int? showQuestions = homeCountToShow(
          fresh: freshQuestions,
          cached: _cachedCounts['questions'],
          localFallback: cacheReady && store.questions.isNotEmpty
              ? store.questions.length
              : null,
        );
        final int? showSubjects = homeCountToShow(
          fresh: freshSubjects,
          cached: _cachedCounts['subjects'],
          localFallback: null,
        );
        final int? showChapters = homeCountToShow(
          fresh: freshChapters,
          cached: _cachedCounts['chapters'],
          localFallback: null,
        );
        final int? showSets = homeCountToShow(
          fresh: freshSets,
          cached: _cachedCounts['sets'],
          localFallback: null,
        );
        final String name = AuthController.instance.profile?.name ?? '';
        final List<QuestionSet> recent = List<QuestionSet>.of(store.sets)
          ..sort((QuestionSet a, QuestionSet b) =>
              b.createdAt.compareTo(a.createdAt));

        // চারটা হিসাব-কার্ডই এখন ট্যাপ করা যায়।
        Widget stat(IconData icon, int? n, String label, Color color,
            VoidCallback onTap,
            {bool animated = false}) {
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                decoration: BoxDecoration(
                  color: kSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kBorder),
                ),
                child: Column(
                  children: <Widget>[
                    Icon(icon, color: color, size: 22),
                    const SizedBox(height: 4),
                    // হিসাব এখনো জানা না থাকলে ০ নয়, …।
                    animated
                        ? AnimatedCountText(n,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: kInk))
                        : Text(n == null ? '…' : numStr(n),
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: kInk)),
                    Text(label,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: kMuted)),
                  ],
                ),
              ),
            ),
          );
        }

        // Lazy builder (akter ২০২৬-১২-২৫ Home scroll আটকে
        // যাওয়া): আগে non-builder ListView-তে Store/Auth-এর
        // প্রতি notify-তে সব Home card আবার build/layout হতো,
        // cacheExtent 600-এ off-screen card-ও। এখন visible+
        // ছোট cache-ই build হয়, scroll-এ rebuild আটকায় না।
        final List<Widget> homeItems = <Widget>[
          // স্বাগতম কার্ড
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[kPrimary, kPrimary2],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        name.isEmpty
                            ? tr('স্বাগতম! 📚', 'Welcome! 📚')
                            : tr('স্বাগতম, $name! 📚', 'Welcome, $name! 📚'),
                        style: TextStyle(
                          color: kOnPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('প্রশ্ন বেছে সেট বানাও, practice করো, পরীক্ষার জন্য তৈরি হও।',
                            'Pick questions, make sets, practice, get exam-ready.'),
                        style: TextStyle(
                            color: kOnPrimary.withValues(alpha: 0.9),
                            fontSize: 13,
                            height: 1.4),
                      ),
                    ],
                  ),
                ),
                const Text('🎓', style: TextStyle(fontSize: 44)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // নতুন প্রশ্ন সত্যিই থাকলেই সুন্দর pill; না থাকলে
          // কোনো icon/pill/text-ই নয়।
          if (AuthController.instance.hasNewQuestions)
            Align(
              alignment: Alignment.centerRight,
              child: reloadNewQuestionsButton(
                syncing: AuthController.instance.syncing,
                onPressed: _refresh,
              ),
            ),
          const Align(
              alignment: Alignment.centerRight, child: _WebUpdateButton()),
          // হিসাব
          Row(
            children: <Widget>[
              // মোট প্রশ্ন → সব প্রশ্নে খোঁজা
              stat(
                  Icons.quiz_outlined,
                  showQuestions,
                  tr('মোট প্রশ্ন', 'Questions'),
                  kPrimary,
                  () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const SearchScreen()),
                      ),
                  animated: true),
              const SizedBox(width: 8),
              // বিষয় → প্র্যাকটিস ট্যাব (ক্লাস/বিষয় বেছে পড়া)
              stat(Icons.menu_book_outlined, showSubjects,
                  tr('বিষয়', 'Subjects'), kAmber, () => exameliaTab.value = 2),
              const SizedBox(width: 8),
              // আমার সেট → সেভ করা ট্যাব
              stat(
                  Icons.folder_special_outlined,
                  showSets,
                  tr('আমার সেট', 'My sets'),
                  modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8)),
                  () => exameliaTab.value = 3),
              const SizedBox(width: 8),
              // অধ্যায় → প্র্যাকটিস ট্যাব (বিষয়ের ভেতরে অধ্যায়ের তালিকা)
              stat(Icons.bookmark_outline, showChapters,
                  tr('অধ্যায়', 'Chapters'), kSky, () => exameliaTab.value = 2),
            ],
          ),
          // বড় 3D কার্ড: প্র্যাকটিস / প্রশ্ন বানানো / সূত্র
          const RepaintBoundary(child: ShelfHome()),
          // বড় বাটন: Search / Auto / Self Test
          const RepaintBoundary(child: QuickActions()),
          // Home-এর নিচের দিকে OMR menu (akter, ২০২৬-১২-২৪)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: kSoft,
                  child: Icon(Icons.radio_button_checked, color: kPrimary),
                ),
                title: Text(tr('OMR শিট', 'OMR sheet'),
                    style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                subtitle: Text(tr(
                    'প্রশ্ন সংখ্যা দিয়ে Generate করে download করো (সাধারণত ৩০টা)',
                    'Enter question count and generate to download (usually 30)')),
                trailing: Icon(Icons.chevron_right, color: kMuted),
                onTap: () => showOmrGenerate(context),
              ),
            ),
          ),
          // Home menu-র নিচে পর্যায় সারণী (akter, ২০২৬-১২-২৪)
          const RepaintBoundary(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 2),
              child: PeriodicTableCard(),
            ),
          ),
          // Website থেকে মোবাইলে app download (akter,
          // ২০২৬-১২-২৪): web Home-এ এই card, app-এর
          // ভেতরে দেখায় না।
          if (kIsWeb)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: kSoft,
                    child: Icon(Icons.download_rounded, color: kPrimary),
                  ),
                  title: Text(tr('অ্যাপ ডাউনলোড করো', 'Download the app'),
                      style:
                          TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                  subtitle: Text(tr('মোবাইলে Examelia app install করো',
                      'Install the Examelia app on your phone')),
                  trailing: Icon(Icons.chevron_right, color: kMuted),
                  onTap: () => showAppDownload(context),
                ),
              ),
            ),
          // নিচে duplicate Practice/Make section নেই — উপরের কার্ডই যথেষ্ট।
          // সাম্প্রতিক সেট
          if (recent.isNotEmpty) ...<Widget>[
            SectionTitle(tr('সাম্প্রতিক সেট', 'Recent sets')),
            ...recent.take(3).map(
                  (QuestionSet set) => Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kAmberSoft,
                        child: Icon(Icons.folder_open, color: kPrimary),
                      ),
                      title: Text(set.name,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: kInk)),
                      subtitle: Text(tr(
                          '${numStr(set.questionIds.length)}টি প্রশ্ন',
                          '${numStr(set.questionIds.length)} questions')),
                      trailing: Icon(Icons.chevron_right, color: kMuted),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SetViewScreen(set: set),
                        ),
                      ),
                    ),
                  ),
                ),
          ],
          if (store.questions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(
                tr('প্রশ্ন আসছে… ইন্টারনেট চালু থাকলে একটু পরেই সব প্রশ্ন দেখা যাবে।',
                    'Questions are loading… with internet on, they will appear shortly.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, height: 1.5),
              ),
            ),
          // Download centre Home-এ নয়, পরিচালনার ভেতরে
          // (akter, ২০২৬-১২-২৫) — Home হালকা থাকে,
          // ওর data খুললেই background-এ load হয়।
        ];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics()),
                cacheExtent: 600,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: homeItems.length,
                itemBuilder: (BuildContext context, int i) =>
                    RepaintBoundary(child: homeItems[i]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SetTab extends StatelessWidget {
  const SetTab({super.key});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: kAmberSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kAmber),
          ),
          child: Text(
            tr('প্রশ্ন বানানোর মোড: ক্লাস ও বিষয় বেছে নাও। তারপর এক স্ক্রিনেই অধ্যায়, ',
                    'Make-questions mode: choose class and subject. Then on one screen, filter by chapter, ') +
                tr('টেক্সটবুক/বোর্ড/স্কুল/কলেজ আর প্রশ্নের ধরন filter করে ',
                    'textbook/board/school/college and question type, ') +
                tr('প্রশ্ন সিলেক্ট করে সেট বানাও।',
                    'select questions and make a set.'),
            style: TextStyle(fontSize: 13, color: kPrimary),
          ),
        ),
        const QuickActions(),
        Expanded(
          child: ClassPicker(
            buttonText: tr('বিষয় বেছে প্রশ্ন সিলেক্ট করো →',
                'Choose a subject and select questions →'),
            onContinue: (int c, String d) =>
                openSubjects(context, c, d, makeMode: true),
          ),
        ),
      ],
    );
  }
}

/// বিষয় = বইয়ের তাক: থাকে থাকে নিচে নিচে বই সাজানো।
/// বইতে ট্যাপ করলে অধ্যায়গুলো পাশাপাশি থাকে আসে।
class SubjectScreen extends StatefulWidget {
  const SubjectScreen({
    super.key,
    required this.classNo,
    required this.division,
    this.makeMode = false,
    this.readMode = false,
    this.targetSetId,
  });
  final int classNo;
  final String division;
  final bool makeMode;
  final bool readMode;

  /// সেভ করা সেটের ভেতর থেকে প্রশ্ন যোগ হলে সেই সেটের id।
  final String? targetSetId;

  @override
  State<SubjectScreen> createState() => _SubjectScreenState();
}

class _SubjectScreenState extends State<SubjectScreen> {
  // বাংলা Version / English Version আলাদা menu (akter,
  // ২০২৬-১২-২২): default বাংলা, দুই version মিশবে না।
  bool _englishVersion = false;

  int get classNo => widget.classNo;
  String get division => widget.division;
  bool get makeMode => widget.makeMode;
  bool get readMode => widget.readMode;

  // Count/section cache: dataVersion বা version menu না
  // বদলালে rebuild-এ আবার হিসাব নয় (akter ২০২৬-১২-২৫
  // Class 6 subject scroll slow — Store/Auth-এর যেকোনো
  // notify-তে পুরো তালিকা + প্রতি tile-এ group scan হতো)।
  int _cacheVersion = -1;
  bool _cacheEnglishVersion = false;
  Map<String, int> _counts = <String, int>{};
  List<(String, List<String>)> _sections = <(String, List<String>)>[];

  @override
  void initState() {
    super.initState();
    // Taxonomy cache (chapter নাম+count) prefs থেকে আগেই:
    // relogin-এর পর subject count যেন local cache-এর
    // ১টা প্রশ্ন দেখে '১টি' না হয় (Build 175)।
    unawaited(Store.instance.loadChapterTaxonomyCache());
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.instance.dataVersion,
      builder: (BuildContext context, int _, Widget? child) =>
          _buildShelves(context),
    );
  }

  Widget _buildShelves(BuildContext context) {
    final List<String> subjects = subjectsForVersion(
        Store.instance.subjectsWithRemote(classNo, division),
        englishVersion: _englishVersion);
    final String title = division.isEmpty
        ? classLabel(classNo)
        : '${classLabel(classNo)} · ${divisionLabel(division)}';
    // Count এক pass-এ, dataVersion অনুযায়ী cache: আগে প্রতি
    // tile-এ দুইবার + বিভাগ অনুযায়ী আবার group scan হতো,
    // scroll-এর মাঝে rebuild হলেই তালিকা আটকাত।
    if (_cacheVersion != Store.instance.dataVersion.value ||
        _cacheEnglishVersion != _englishVersion) {
      _cacheVersion = Store.instance.dataVersion.value;
      _cacheEnglishVersion = _englishVersion;
      final Map<(String, bool, int, String), int> grouped =
          Store.instance.groupCounts;
      final Map<String, int> counts = <String, int>{};
      final Map<String, Set<String>> divisionsOf = <String, Set<String>>{};
      for (final String sub in subjects) {
        final String? banglaOfEv = banglaSubjectForEnglishVersion(sub);
        int total = 0;
        final Set<String> divs = <String>{};
        grouped.forEach(((String, bool, int, String) key, int n) {
          final (String qSub, bool evQ, int qClass, String qDiv) = key;
          if (!classVisibleIn(qClass, classNo)) return;
          final bool match = banglaOfEv != null
              ? evQ &&
                  (qSub == sub ||
                      subjectMatchesInClass(qClass, qSub, classNo, banglaOfEv))
              : !evQ && subjectMatchesInClass(qClass, qSub, classNo, sub);
          if (!match) return;
          total += n;
          for (final String d in divisions) {
            if (subjectVisibleInDivision(classNo, sub, qDiv, d)) {
              divs.add(d);
            }
          }
        });
        // আসল মোট server taxonomy-তে; local cache শুধু
        // download করা অংশ। দুটোর বড়টাই সত্যের কাছাকাছি।
        final int taxonomyTotal =
            Store.instance.subjectTaxonomyTotal(classNo, sub);
        counts[sub] = taxonomyTotal > total ? taxonomyTotal : total;
        divisionsOf[sub] = divs;
      }
      _counts = counts;
      final List<(String, List<String>)> sections = <(String, List<String>)>[];
      if (classNo > 8) {
        for (final String d in divisions) {
          final List<String> inDiv = subjects.where((String sub) {
            final String banglaSub = banglaSubjectForEnglishVersion(sub) ?? sub;
            return (divisionsOf[sub]?.contains(d) ?? false) ||
                subjectsFor(classNo, d).contains(banglaSub);
          }).toList();
          if (inDiv.isNotEmpty) sections.add((divisionLabel(d), inDiv));
        }
        if (sections.isEmpty) sections.add((title, subjects));
      } else {
        sections.add(('', subjects));
      }
      _sections = sections;
    }
    final List<(String, List<String>)> sections = _sections;

    Future<void> openSubject(String sub, int count) async {
      // বিষয় খুললেই অধ্যায়ের তালিকা — পুরো বিষয় download
      // popup নেই (akter, ২০২৬-১২-২২)। প্রশ্ন অধ্যায়ের
      // ভেতরে database থেকে পেজ ধরে (২৫টা করে) আসবে।
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChapterShelfScreen(
            classNo: classNo,
            division: division,
            subject: sub,
            makeMode: makeMode,
            readMode: readMode,
            targetSetId: widget.targetSetId,
          ),
        ),
      );
    }

    Widget tile(String sub) {
      final int count = _counts[sub] ?? 0;
      final String? banglaOfEv = banglaSubjectForEnglishVersion(sub);
      final bool isEv = banglaOfEv != null;
      final String evClass = classNo == 9
          ? 'SSC'
          : classNo == 11
              ? 'HSC'
              : 'Class $classNo';
      return subjectRow(
        subject: banglaOfEv ?? sub,
        title: sub,
        subtitle: isEv
            ? count > 0
                ? '$evClass · $count questions'
                : 'Coming'
            : count > 0
                ? tr('${numStr(count)}টি প্রশ্ন', '${numStr(count)} questions')
                : tr('প্রশ্ন আসছে', 'Coming'),
        onTap: () => openSubject(sub, count),
      );
    }

    // Lazy builder: সব subject row একসঙ্গে build নয়,
    // scroll-এ যেটা আসে সেটাই (Class 6-এ ২১টা বিষয়)।
    final List<Object> items = <Object>[
      VersionMenu(
        englishVersion: _englishVersion,
        onChanged: (bool v) => setState(() => _englishVersion = v),
      ),
      const SizedBox(height: 6),
      SectionTitle(readMode
          ? tr('বিষয় বেছে পড়ো', 'Pick a subject to read')
          : makeMode
              ? tr(
                  'বিষয় বেছে প্রশ্ন বানাও', 'Pick a subject to make questions')
              : tr('বিষয় বেছে প্র্যাকটিস করো', 'Pick a subject to practice')),
      // Cache এখনো ওঠেনি: ফাঁকা/'Coming' নয়, searching অবস্থা।
      if (!Store.instance.cacheLoaded) chapterSearchingRow(),
      for (final (String label, List<String> subs) in sections) ...<Object>[
        if (label.isNotEmpty) label,
        ...subs,
      ],
    ];
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(title),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
            itemCount: items.length,
            itemBuilder: (BuildContext context, int i) {
              final Object item = items[i];
              if (item is Widget) return item;
              final String text = item as String;
              // Section label বিভাগের নাম; subject নামের সঙ্গে
              // মিললে label-ই আগে (বিভাগ নাম বিষয় নয়)।
              if (divisions.map(divisionLabel).contains(text) &&
                  !subjects.contains(text)) {
                return Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Text(text,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: kPrimary)),
                );
              }
              return RepaintBoundary(child: tile(text));
            },
          ),
        ),
      ),
    );
  }
}

/// অধ্যায়ের তালিকা: ছোট icon + নামের row (আগের filter ধরন)।
/// সিলেক্ট করা থাকলে যেকোনো screen থেকে সেট বানানো যাবে —
/// passage/chapter screen-এ সিলেকশন আটকে থাকবে না।
Widget selectionCreateBar(BuildContext context,
    {int? classNo, String? subject, String? targetSetId}) {
  return ValueListenableBuilder<int>(
    valueListenable: Store.instance.selectionVersion,
    builder: (BuildContext context, int _, Widget? child) {
      // শুধু এই class+subject draft-এর count — অন্য ক্লাসের
      // সিলেকশন এখানে দেখাবে না (akter ২০২৬-১২-২৪)।
      final int n = (classNo != null && subject != null)
          ? Store.instance.selectedCountFor(classNo, subject)
          : Store.instance
              .selectedIdsForScopeKey(Store.instance.activeSelectionScope())
              .length;
      if (n == 0) return const SizedBox.shrink();
      return SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: kPrimary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  tr('${numStr(n)}টি সিলেক্ট করা', '$n selected'),
                  style:
                      TextStyle(color: kOnPrimary, fontWeight: FontWeight.w700),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAmber,
                  foregroundColor: kOnPrimary,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => SortScreen(
                          classNo: classNo,
                          subject: subject,
                          targetSetId: targetSetId)),
                ),
                child: Text(targetSetId == null
                    ? tr('সেট তৈরি করুন →', 'Create set →')
                    : tr('এই সেটে যোগ করো →', 'Add to this set →')),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Shelf-এর একটা সারি (lazy ListView.builder-এর item):
/// header / topic / chapter / loading — সব সারি একসঙ্গে
/// build হয় না, scroll-এ যেটা আসে সেটাই (akter
/// ২০২৬-১২-২৫ slowness audit: HSC English 2nd-এ ৫২টা
/// topic row আগে এক build-এই তৈরি হতো)।
sealed class _ShelfItem {
  const _ShelfItem();
}

class _ShelfWidget extends _ShelfItem {
  const _ShelfWidget(this.widget);
  final Widget widget;
}

class _ShelfSectionTitle extends _ShelfItem {
  const _ShelfSectionTitle(this.title, this.peach);
  final String title;
  final bool peach;
}

class _ShelfTopic extends _ShelfItem {
  const _ShelfTopic(this.topic, this.number, this.peach);
  final EnglishTopic topic;
  final int number;
  final bool peach;
}

class _ShelfChapter extends _ShelfItem {
  const _ShelfChapter(this.chapter);
  final String chapter;
}

class _ShelfLoading extends _ShelfItem {
  const _ShelfLoading();
}

/// অধ্যায় খুঁজছি — chapter list দেরিতে এলে ফাঁকা নয়
/// (akter ২০২৬-১২-২৫: English 2nd-এর প্রথম chapter
/// All Chapters-এর নিচে দেরিতে আসত, ততক্ষণ ফাঁকা)।
Widget chapterSearchingRow() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text(tr('অধ্যায় খুঁজছি…', 'Searching chapters…'),
              style: TextStyle(color: kMuted, fontWeight: FontWeight.w700)),
        ],
      ),
    );

class ChapterShelfScreen extends StatefulWidget {
  const ChapterShelfScreen({
    super.key,
    required this.classNo,
    required this.division,
    required this.subject,
    this.makeMode = false,
    this.readMode = false,
    this.targetSetId,
  });
  final int classNo;
  final String division;
  final String subject;
  final bool makeMode;
  final bool readMode;
  final String? targetSetId;

  @override
  State<ChapterShelfScreen> createState() => _ChapterShelfScreenState();
}

class _ChapterShelfScreenState extends State<ChapterShelfScreen> {
  // Count scan cache: dataVersion না বদলালে rebuild-এ আবার
  // পুরো বিষয়ের cache scan নয় (scroll/rebuild slowness)।
  int _countsVersion = -1;
  Map<String, int> _chapterCounts = <String, int>{};
  Map<String, int> _chapterDone = <String, int>{};

  int get classNo => widget.classNo;
  String get division => widget.division;
  String get subject => widget.subject;
  bool get makeMode => widget.makeMode;
  bool get readMode => widget.readMode;

  @override
  void initState() {
    super.initState();
    // Subject click-এর পরেই taxonomy (শুধু chapter নাম+count,
    // প্রশ্ন নয়) background-এ; prefs cache আগে উঠলে তালিকা
    // সঙ্গে সঙ্গে, server refresh পেছনে (akter ২০২৬-১২-২৫)।
    unawaited(() async {
      await Store.instance.loadChapterTaxonomyCache();
      await AuthController.instance.ensureChapterTaxonomy(classNo, subject);
    }());
  }

  void _refreshCounts() {
    final int v = Store.instance.dataVersion.value;
    if (v == _countsVersion) return;
    _countsVersion = v;
    final Map<String, int> counts = <String, int>{
      ...Store.instance.chapterTaxonomyCounts(classNo, subject),
    };
    final Map<String, int> done = <String, int>{};
    final Map<String, int> cacheCounts = <String, int>{};
    for (final Question q
        in Store.instance.questionsForSubject(classNo, subject)) {
      if (!questionMatchesSubject(q, classNo, subject)) continue;
      cacheCounts[q.chapter] = (cacheCounts[q.chapter] ?? 0) + 1;
      if (Store.instance.reactions.containsKey(q.id)) {
        done[q.chapter] = (done[q.chapter] ?? 0) + 1;
      }
    }
    cacheCounts.forEach((String ch, int n) {
      if (n > (counts[ch] ?? 0)) counts[ch] = n;
    });
    _chapterCounts = counts;
    _chapterDone = done;
  }

  void _openChapter(String chapter) {
    // অধ্যায় খুললেই প্রশ্ন database থেকে পেজ ধরে (২৫টা)
    // আসবে — পুরো বিষয় load নয়, download popup-ও নয়।
    if (readMode) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ChapterSheetScreen(
            classNo: classNo, subject: subject, chapter: chapter),
      ));
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => QuestionScreen(
          classNo: classNo,
          division: division,
          subject: subject,
          chapter: chapter,
          makeMode: makeMode,
          targetSetId: widget.targetSetId,
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    // শুধু data বদলালে rebuild — Store-এর যেকোনো notify-তে
    // (background sync/download) shelf আবার তৈরি নয়।
    return ValueListenableBuilder<int>(
      valueListenable: Store.instance.dataVersion,
      builder: (BuildContext context, int _, Widget? child) =>
          _buildShelf(context),
    );
  }

  Widget _buildShelf(BuildContext context) {
    _refreshCounts();
    final List<String> chapters =
        Store.instance.chaptersWithRemote(subject, classNo);
    final int c = normalizeClassNo(classNo);
    final bool englishSubject =
        canonicalSubject(subject).toLowerCase().contains('english') ||
            canonicalSubject(subject).contains('ইংরেজি');
    final bool showPassage = isEnglishFirstPaper(classNo, subject) ||
        (c >= 1 && c <= 5 && englishSubject);
    final List<EnglishSection> sections = englishSectionsFor(classNo, subject);
    // English 1st Class 6/SSC/HSC: Seen/Unseen box-এর নিচে
    // preview section (akter ২০২৬-১২-২৫) — duplicate chapter
    // তালিকা নয়। Class 7–8 English 1st: textbook Unit
    // তালিকাই preview-র সাজ, passage entry ওপরে থাকবে।
    // SSC/HSC English 2nd-এও section তালিকাই pattern —
    // নিচে আবার সব chapter (old patternসহ) নয়
    // (akter, 2026-12-26: new pattern only)।
    final bool hideChapterList =
        (isEnglishFirstPaper(classNo, subject) && c != 7 && c != 8) ||
            ((c == 9 || c == 11) && isEnglishSecondPaper(classNo, subject));
    final bool taxonomyReady =
        Store.instance.hasChapterTaxonomy(classNo, subject);

    final List<_ShelfItem> items = <_ShelfItem>[
      const _ShelfWidget(_CacheSaveWarning()),
      if (samplePaperFor(classNo, subject) != null)
        _ShelfWidget(
            EnglishSampleEntryCard(classNo: classNo, subject: subject)),
      if (showPassage)
        _ShelfWidget(EnglishPassageEntry(
            classNo: classNo,
            subject: subject,
            makeMode: makeMode,
            targetSetId: widget.targetSetId)),
      if ((c == 1 || c == 2) && englishSubject)
        _ShelfWidget(ClassOneEnglishGuideCard(
          classNo: classNo,
          onUnit: (String unit) => _openChapter(resolveEnglishTopicChapter(
              EnglishTopic(unit, chapter: unit), chapters)),
        )),
    ];
    int topicNumber = 0;
    for (final EnglishSection section in sections) {
      items.add(_ShelfSectionTitle(section.title, section.peach));
      for (final EnglishTopic topic in section.topics) {
        topicNumber++;
        // বামে sample-এর Q নম্বরই (Matching Q6, Dialogue
        // Q11) — section-এর ভেতরের ক্রমিক ১/২ নয়, নইলে
        // marks chip-এর Q-label-এর সঙ্গে মিলত না।
        final RegExpMatch? qm = RegExp(r'Q(\d+)').firstMatch(topic.marks) ??
            RegExp(r'^Q(\d+)').firstMatch(topic.title);
        items.add(_ShelfTopic(topic,
            qm == null ? topicNumber : int.parse(qm.group(1)!), section.peach));
      }
    }
    if (!hideChapterList) {
      items.add(_ShelfWidget(SectionTitle(
          (c == 7 || c == 8) && isEnglishFirstPaper(classNo, subject)
              ? tr('Textbook Units — Unit বেছে নাও', 'Textbook Units')
              : c <= 5 && englishSubject
                  ? tr('Unit বেছে নাও', 'Choose a unit')
                  : tr('অধ্যায় বেছে নাও', 'Choose a chapter'))));
      items.add(_ShelfWidget(Card(
        child: ListTile(
          leading: Icon(Icons.library_books, color: kPrimary),
          title: Text(tr('সব অধ্যায়ের প্রশ্ন', 'All chapters'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Icon(Icons.chevron_right, color: kMuted),
          onTap: () => _openChapter(''),
        ),
      )));
      if (chapters.isEmpty && !taxonomyReady) {
        // তালিকা আসছে — ফাঁকা নয়, searching অবস্থা।
        items.add(const _ShelfLoading());
      }
      for (final String ch in chapters) {
        items.add(_ShelfChapter(ch));
      }
    }

    Widget buildItem(_ShelfItem item) {
      switch (item) {
        case _ShelfWidget(:final Widget widget):
          return widget;
        case _ShelfSectionTitle(:final String title, :final bool peach):
          return Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Text(title,
                style: TextStyle(
                    color: peach ? kAmber : kPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900)),
          );
        case _ShelfTopic(
            :final EnglishTopic topic,
            :final int number,
            :final bool peach
          ):
          return RepaintBoundary(
            child: Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                leading: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: (peach ? kAmberSoft : kSoft),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(numStr(number),
                      style: TextStyle(
                          color: peach ? kAmber : kPrimary,
                          fontWeight: FontWeight.w900,
                          fontSize: 13)),
                ),
                title: Text(topic.title,
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        fontSize: 15)),
                subtitle: topic.subtitle.isEmpty
                    ? null
                    : Text(topic.subtitle,
                        style: TextStyle(color: kMuted, fontSize: 12.5)),
                trailing: topic.marks.isEmpty
                    ? Icon(Icons.chevron_right, color: kMuted, size: 20)
                    : Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: kSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(topic.marks,
                            style: TextStyle(
                                color: kPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w800)),
                      ),
                onTap: () {
                  // Poem topic (Q10/Q8/Q11 Theme) database list
                  // নয় — সরাসরি poem list (root, Make-ও একই)।
                  final String t = topic.title.toLowerCase();
                  final bool poemTopic =
                      isEnglishFirstPaper(classNo, subject) &&
                          (t.contains('poem') || t.contains('theme'));
                  if (poemTopic) {
                    Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        backgroundColor: kBg,
                        appBar: AppBar(
                          leading: exameliaBackButton(context),
                          title: const Text('Poems'),
                        ),
                        body: Padding(
                          padding: const EdgeInsets.all(16),
                          child: EnglishPassageEntry(
                            classNo: classNo,
                            subject: subject,
                            makeMode: makeMode,
                            targetSetId: widget.targetSetId,
                            autoOpenPoems: true,
                          ),
                        ),
                      ),
                    ));
                  } else {
                    _openChapter(resolveEnglishTopicChapter(topic, chapters));
                  }
                },
              ),
            ),
          );
        case _ShelfLoading():
          return chapterSearchingRow();
        case _ShelfChapter(:final String chapter):
          final int count = _chapterCounts[chapter] ?? 0;
          final bool downloaded =
              Store.instance.isChapterDownloaded(classNo, subject, chapter);
          return RepaintBoundary(
            child: subjectRow(
              subject: subject,
              title: chapter,
              subtitle: downloaded
                  ? count > 0
                      ? tr(
                          'download করা ✓ · ${numStr(count)}টি প্রশ্ন · offline চলবে',
                          'Downloaded ✓ · $count questions · works offline')
                      : tr('download করা ✓ · offline চলবে',
                          'Downloaded ✓ · works offline')
                  : count == 0
                      ? emptyChapterLabel(false)
                      : tr(
                          '${numStr(_chapterDone[chapter] ?? 0)}/${numStr(count)} প্র্যাকটিস',
                          '${_chapterDone[chapter] ?? 0}/$count practiced'),
              onTap: () => _openChapter(chapter),
            ),
          );
      }
    }

    return Scaffold(
      bottomNavigationBar: makeMode
          ? selectionCreateBar(context,
              classNo: classNo,
              subject: subject,
              targetSetId: widget.targetSetId)
          : null,
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(subjectLabel(subject)),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: items.length,
            itemBuilder: (BuildContext context, int i) => buildItem(items[i]),
          ),
        ),
      ),
    );
  }
}

class _CacheSaveWarning extends StatelessWidget {
  const _CacheSaveWarning();
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Store.instance.cacheSaveFailed,
      builder: (BuildContext c, bool failed, Widget? _) => failed
          ? Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                tr('Offline cache সেভ হয়নি — internet থাকলে সব চলবে।',
                    'Offline cache not saved — everything works with internet.'),
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// অধ্যায় শীট: প্রশ্ন+উত্তর বইয়ের পাতার মতো পড়া।
class ChapterSheetScreen extends StatefulWidget {
  const ChapterSheetScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.chapter,
  });
  final int classNo;
  final String subject;
  final String chapter;
  @override
  State<ChapterSheetScreen> createState() => _ChapterSheetScreenState();
}

class _ChapterSheetScreenState extends State<ChapterSheetScreen> {
  bool _showAll = false;
  final Set<String> _open = <String>{};
  List<Question>? _qsCache;
  int _qsVersion = -1;

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    // Pack download শেষ হলে খোলা sheet নিজে নিজেই refresh হবে।
    return ValueListenableBuilder<int>(
      valueListenable: Store.instance.dataVersion,
      builder: (BuildContext context, int _, Widget? child) =>
          _buildSheet(context),
    );
  }

  Widget _buildSheet(BuildContext context) {
    // Local scan dataVersion অনুযায়ী cache: উত্তর খোলা/বন্ধে
    // প্রতি rebuild-এ subject আবার scan নয়। Local-only বলে
    // loading state নেই — খালি হলে সৎ empty message।
    final int v = Store.instance.dataVersion.value;
    if (_qsCache == null || _qsVersion != v) {
      _qsVersion = v;
      _qsCache = Store.instance
          .questionsForSubject(widget.classNo, widget.subject)
          .where((Question q) =>
              questionMatchesSubject(q, widget.classNo, widget.subject) &&
              chapterMatches(q.chapter, widget.chapter))
          .toList();
    }
    final List<Question> qs = _qsCache!;
    final String title =
        widget.chapter.isEmpty ? widget.subject : widget.chapter;
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(title),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
            tooltip: _showAll
                ? tr('উত্তর লুকাও', 'Hide answers')
                : tr('সব উত্তর দেখাও', 'Show all answers'),
            icon: Icon(_showAll ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _showAll = !_showAll),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: <Widget>[
              Expanded(
                child: qs.isEmpty
                    ? emptyQuestionsView(context,
                        classNo: widget.classNo,
                        division: '',
                        subject: widget.subject,
                        downloadedMessage: tr('এই অধ্যায়ে এখনো প্রশ্ন নেই',
                            'No questions in this chapter yet'))
                    : ListView.builder(
                        cacheExtent: 600,
                        padding: const EdgeInsets.all(16),
                        itemCount: qs.length +
                            (practiceInstructionFor(widget.chapter, qs)
                                    .isNotEmpty
                                ? 1
                                : 0),
                        itemBuilder: (BuildContext context, int rawI) {
                          final String sheetInstruction =
                              practiceInstructionFor(widget.chapter, qs);
                          if (sheetInstruction.isNotEmpty && rawI == 0) {
                            return instructionHeaderCard(sheetInstruction,
                                marks: englishPatternSlotFor(
                                            classNo: widget.classNo,
                                            subject: widget.subject,
                                            chapter: widget.chapter,
                                            stem: qs.first.stem)
                                        ?.marksText ??
                                    '');
                          }
                          final int i =
                              rawI - (sheetInstruction.isNotEmpty ? 1 : 0);
                          final Question q = qs[i];
                          final bool open = _showAll || _open.contains(q.id);
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  questionStemBlock(
                                      i + 1,
                                      q,
                                      TextStyle(
                                          color: kInk,
                                          fontSize: 16.5,
                                          height: 1.55),
                                      hideInstruction: true),
                                  if (q.options.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: 8),
                                    LayoutBuilder(
                                      builder: (BuildContext context,
                                              BoxConstraints box) =>
                                          Wrap(
                                        spacing: 18,
                                        runSpacing: 4,
                                        children: List<Widget>.generate(
                                          q.options.length,
                                          (int j) => SizedBox(
                                            width: mcqOptionColumns(q.options,
                                                        box.maxWidth) ==
                                                    1
                                                ? box.maxWidth
                                                : min(320,
                                                    (box.maxWidth - 18) / 2),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                optionCircleLetter(j <
                                                        optionLettersForSubject(
                                                                q.subject)
                                                            .length
                                                    ? optionLettersForSubject(
                                                        q.subject)[j]
                                                    : numStr(j + 1)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: MathText(q.options[j],
                                                      style: TextStyle(
                                                          color: kInk)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (q.answer.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: 8),
                                    if (open)
                                      MathText(
                                          '${tr('উত্তর', 'Answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}',
                                          answerSteps: true,
                                          style: TextStyle(
                                              color: kPrimary,
                                              fontWeight: FontWeight.w700,
                                              height: 1.5))
                                    else
                                      TextButton.icon(
                                        onPressed: () =>
                                            setState(() => _open.add(q.id)),
                                        icon: const Icon(Icons.visibility,
                                            size: 17),
                                        label: Text(
                                            tr('উত্তর দেখো', 'Show answer')),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: ElevatedButton.icon(
                  onPressed: qs.isEmpty
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  PracticeScreen(title: title, questions: qs),
                            ),
                          ),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(
                      tr('এই অধ্যায় প্র্যাকটিস করো', 'Practice this chapter')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// এক স্ক্রিনে filter + প্রশ্নের তালিকা (daricomma ধাঁচে, Examelia রঙে)।
/// Desktop-এ বামে filter sidebar, মোবাইলে filter sheet।
/// সিলেক্ট করা প্রশ্ন filter বদলালেও থেকে যায়।
/// Download popup/top bar-এর অবস্থা: '' = কিছু নয়,
/// 'new' = download করা নেই, 'update' = download করা আছে কিন্তু
/// server-এ নতুন প্রশ্ন এসেছে।
String chapterDownloadState({
  required bool downloaded,
  required int serverTotal,
  required int localCount,
}) {
  if (!downloaded) return 'new';
  if (serverTotal > 0 && localCount < serverTotal) return 'update';
  return '';
}

/// Grammar নিয়মের cache key (কার্ড + chapter download একই)।
String grammarRulesCacheKey(int classNo, String subject) =>
    'grammar_rules_${normalizeClassNo(classNo)}_$subject';

/// Chapter নামের সঙ্গে grammar topic মেলানো: exact chapter,
/// নয়তো keyword substring (সবচেয়ে লম্বা keyword জেতে)।
Map<dynamic, dynamic>? matchGrammarTopic(List<dynamic> topics, String chapter) {
  final String ch = chapter.trim().toLowerCase();
  if (ch.isEmpty) return null;
  Map<dynamic, dynamic>? best;
  int bestLen = -1;
  for (final dynamic e in topics) {
    if (e is! Map) continue;
    final String tChapter = '${e['chapter'] ?? ''}'.trim().toLowerCase();
    if (tChapter.isNotEmpty && tChapter == ch) return e;
    final List<dynamic> kws =
        e['keywords'] is List ? e['keywords'] as List<dynamic> : <dynamic>[];
    for (final dynamic k in kws) {
      final String kw = '$k'.trim().toLowerCase();
      if (kw.isNotEmpty && ch.contains(kw) && kw.length > bestLen) {
        best = e;
        bestLen = kw.length;
      }
    }
    final String title = '${e['title'] ?? ''}'.trim().toLowerCase();
    if (title.isNotEmpty && ch.contains(title) && title.length > bestLen) {
      best = e;
      bestLen = title.length;
    }
  }
  return best;
}

/// English grammar নিয়মের কার্ড (akter, ২০২৬-১২-২৫): প্রশ্নের
/// আগে নিয়ম+example, passage-এর মতো hide/show। Pack file
/// storage থেকে একবার এসে ফোনে cache — chapter download-এও
/// একই cache ভরে, তাই offline-এ নিয়ম+প্রশ্ন+উত্তর সব চলে।
/// Pack/topic না থাকলে কিছুই দেখায় না (আগের মতোই)।
class GrammarRulesCard extends StatefulWidget {
  const GrammarRulesCard({
    super.key,
    required this.classNo,
    required this.subject,
    required this.chapter,
  });
  final int classNo;
  final String subject;
  final String chapter;

  @override
  State<GrammarRulesCard> createState() => _GrammarRulesCardState();
}

class _GrammarRulesCardState extends State<GrammarRulesCard> {
  Map<dynamic, dynamic>? _topic;
  bool _show = true;
  // একই pack প্রতি chapter entry-তে আবার decode নয়।
  static String _decodedKey = '';
  static List<dynamic> _decodedTopics = const <dynamic>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  bool _apply(String? json) {
    if (json == null || json.isEmpty || !mounted) return false;
    try {
      final String key = '${json.length}:${json.hashCode}';
      if (key != _decodedKey) {
        final dynamic decoded = jsonDecode(json);
        _decodedTopics = decoded is Map && decoded['topics'] is List
            ? decoded['topics'] as List<dynamic>
            : <dynamic>[];
        _decodedKey = key;
      }
      final List<dynamic> topics = _decodedTopics;
      final Map<dynamic, dynamic>? topic =
          matchGrammarTopic(topics, widget.chapter);
      if (topic != null && mounted) {
        setState(() => _topic = topic);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _load() async {
    final String key = grammarRulesCacheKey(widget.classNo, widget.subject);
    bool cachedHit = false;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      cachedHit = _apply(prefs.getString(key));
    } catch (_) {}
    // Cache-এ এই topic-এর নিয়ম থাকলে প্রতি English অধ্যায়ে
    // ঢুকলেই পুরো grammar pack download + SharedPreferences
    // write নয় (scroll/entry slow, akter ২০২৬-১২-২৫)।
    // Chapter download grammar pack refresh করে।
    if (cachedHit) return;
    try {
      final String? json =
          await downloadGrammarRulesPack(widget.classNo, widget.subject)
              .timeout(const Duration(seconds: 25));
      if (json != null && json.isNotEmpty) {
        _apply(json);
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(key, json);
      }
    } catch (_) {
      // Offline/pack নেই: cache-এর নিয়মই থাকবে, error দেখানো নয়।
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<dynamic, dynamic>? topic = _topic;
    if (topic == null) return const SizedBox.shrink();
    final List<dynamic> rules =
        topic['rules'] is List ? topic['rules'] as List<dynamic> : <dynamic>[];
    if (rules.isEmpty) return const SizedBox.shrink();
    final String title = '${topic['title'] ?? 'Grammar Rules'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Container(
        decoration: BoxDecoration(
          color: kAmberSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kAmber.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => _show = !_show),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.menu_book, size: 19, color: kPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('নিয়ম: $title', 'Rules: $title'),
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: kPrimary),
                      ),
                    ),
                    Text(
                      _show
                          ? tr('লুকাও', 'Hide')
                          : tr('নিয়ম দেখো', 'Show rules'),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: kPrimary),
                    ),
                    Icon(
                        _show
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        color: kPrimary),
                  ],
                ),
              ),
            ),
            if (_show)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (int i = 0; i < rules.length; i++)
                      if (rules[i] is Map) ...<Widget>[
                        Text(
                          '${numStr(i + 1)}. ${(rules[i] as Map)['rule'] ?? ''}',
                          style: const TextStyle(fontSize: 14, height: 1.35),
                        ),
                        if ('${(rules[i] as Map)['example'] ?? ''}'
                            .trim()
                            .isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 1, 0, 2),
                            child: Text(
                              'Example: ${(rules[i] as Map)['example']}',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.35,
                                  color: kPrimary,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        if ('${(rules[i] as Map)['note'] ?? ''}'
                            .trim()
                            .isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 0, 2),
                            child: Text(
                              '${(rules[i] as Map)['note']}',
                              style: TextStyle(
                                  fontSize: 12.5, height: 1.35, color: kMuted),
                            ),
                          ),
                        const SizedBox(height: 5),
                      ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// English 2nd Paper-এর ওপরে Grammar Note PDF বাটন
/// (akter, ২০২৬-১২-২৫): ওই class-এর সব grammar নিয়ম +
/// example এক PDF-এ। Tap-এর আগে কিছুই load হয় না —
/// cache থাকলে সেখান থেকে, না থাকলে pack download করে।
class GrammarNotePdfButton extends StatefulWidget {
  const GrammarNotePdfButton(
      {super.key, required this.classNo, required this.subject});
  final int classNo;
  final String subject;
  @override
  State<GrammarNotePdfButton> createState() => _GrammarNotePdfButtonState();
}

class _GrammarNotePdfButtonState extends State<GrammarNotePdfButton> {
  bool _busy = false;

  Future<void> _download() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      String? json;
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        json = prefs
            .getString(grammarRulesCacheKey(widget.classNo, widget.subject));
      } catch (_) {}
      if ((json == null || json.isEmpty) && mounted) {
        json = await showFilePackDownloading<String?>(
          context,
          tr('Grammar Note', 'Grammar Note'),
          (PackDownloadProgress onProgress) => downloadGrammarRulesPack(
              widget.classNo, widget.subject,
              onProgress: onProgress),
        );
        if (json != null && json.isNotEmpty) {
          try {
            final SharedPreferences prefs =
                await SharedPreferences.getInstance();
            await prefs.setString(
                grammarRulesCacheKey(widget.classNo, widget.subject), json);
          } catch (_) {}
        }
      }
      List<dynamic> topics = <dynamic>[];
      if (json != null && json.isNotEmpty) {
        final dynamic decoded = jsonDecode(json);
        if (decoded is Map && decoded['topics'] is List) {
          topics = decoded['topics'] as List<dynamic>;
        }
      }
      if (!mounted) return;
      if (topics.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'এই class-এর grammar note এখনো আসেনি — ইন্টারনেট চালু করে আবার চেষ্টা করো',
                'Grammar note for this class is not available yet — check internet and try again'))));
        return;
      }
      final String cls = classLabel(widget.classNo);
      pushNotePdf(
        context,
        title: tr('$cls · English Grammar Note', '$cls · English Grammar Note'),
        subtitle: tr('সব নিয়ম ও example একসঙ্গে · Examelia',
            'All rules and examples together · Examelia'),
        filename:
            'Examelia-Grammar-Note-Class-${normalizeClassNo(widget.classNo)}.pdf',
        items: grammarNoteItems(topics),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('PDF বানানো যায়নি — আবার চেষ্টা করো',
                'Could not make the PDF — please try again'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
      child: ElevatedButton.icon(
        onPressed: _busy ? null : _download,
        icon: _busy
            ? const SizedBox(
                width: 18, height: 18, child: CircularProgressIndicator())
            : const Icon(Icons.picture_as_pdf_outlined),
        label: Text(
            tr('Grammar Note PDF download করো', 'Download Grammar Note PDF')),
      ),
    );
  }
}

/// প্রশ্নের তালিকা scroll-এ ওপরের bar লুকানো/দেখানো
/// (akter, ২০২৬-১২-২৪): নিচে পড়তে scroll করলে search/count/
/// download/উপ-অধ্যায় bar লুকিয়ে প্রশ্নের জায়গা বাড়বে; ওপরে
/// scroll করলে বা একদম ওপরে এলে আবার দেখাবে। ছোট নড়াচড়ায়
/// ঝলক নয় — জমা delta threshold পেরোলেই বদলায়।
bool nextQuestionBarsVisible({
  required bool visible,
  required double offset,
  required double accumulatedDelta,
}) {
  if (offset <= 8) return true;
  if (accumulatedDelta > 48) return false;
  if (accumulatedDelta < -32) return true;
  return visible;
}

/// Test-এ server fetch বদলে দেওয়ার hook (offline/downloaded
/// অধ্যায়ের regression test): null হলে আসল server query-ই।
@visibleForTesting
Future<QuestionPageResult> Function({
  required int classNo,
  required String division,
  required String subject,
  required String chapter,
  required Set<String> sources,
  required Set<String> types,
  required Set<String> boards,
  required String year,
  required String search,
  required int page,
  required String subChapter,
})? questionPageFetcherOverride;

class QuestionScreen extends StatefulWidget {
  const QuestionScreen({
    super.key,
    required this.classNo,
    required this.division,
    required this.subject,
    this.chapter = '',
    this.makeMode = false,
    this.targetSetId,
  });
  final int classNo;
  final String division;
  final String subject;
  final String chapter;

  /// true = প্রশ্ন বানানোর মোড: সিলেক্ট বক্স, প্রশ্ন যোগ/edit, সেট তৈরি।
  /// false = প্র্যাকটিস/পড়ার মোড: শুধু প্রশ্ন, নিচে উত্তর (সিলেক্ট নেই)।
  final bool makeMode;
  final String? targetSetId;

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> {
  late int _classNo;
  late String _division;
  late String _subject;
  // বাংলা/English Version menu (akter, ২০২৬-১২-২২): যে বই দিয়ে
  // ঢুকেছে সেই version-ই প্রথমে, filter-এ বদলানো যাবে।
  bool _englishVersion = false;
  String _chapter = '';
  // উপ-অধ্যায় filter ('' সব / kSubChapterGeneral সাধারণ /
  // নির্দিষ্ট tag); শুধু গণিত+উচ্চতর গণিতে chip আসে।
  String _subChapter = '';
  final Set<String> _sources = <String>{};
  // একাধিক ধরন একসঙ্গে বাছা যায় (MCQ+CQ+Short যেকোনো
  // ২-৩টা); খালি = সব ধরন (akter, ২০২৬-১২-২৪)।
  final Set<String> _types = <String>{};
  final Set<String> _boardsSel = <String>{};
  String _year = '';
  String _search = '';
  final TextEditingController _searchCtl = TextEditingController();
  Timer? _searchTimer;
  String _reaction = ''; // '' / got / wrong / doubt
  String _priority = ''; // '' / high / medium / low
  int _minRating = 0;
  final Set<String> _openSections = <String>{'chapter', 'source'};

  /// Server pagination (daricomma ধাঁচে, akter ২০২৬-১২-২২):
  /// একবারে ২৫টা প্রশ্ন database থেকে, Next/আগের/নম্বর পেজে
  /// তালিকা বদলে যায় (append নয়)। পুরো বিষয় download নয়;
  /// download শুধু অধ্যায় ধরে, তালিকার ওপরে বাটনে percentসহ।
  int _page = 1;
  List<Question> _pageQuestions = <Question>[];
  int _total = 0;
  bool _loadingPage = false;
  // Progressive loading (akter, ২০২৬-১২-২৫): প্রথম ৫টা
  // প্রশ্ন সঙ্গে সঙ্গে, বাকিটা পেছনে এসে নিচে যোগ হয় —
  // পুরো পেজের অপেক্ষায় ফাঁকা screen নয়।
  int _revealCount = kQuestionsPerPage;
  Timer? _revealTimer;
  bool get _revealing => _revealCount < kQuestionsPerPage;
  String _pageError = '';
  String _loadedSig = '';
  int _loadToken = 0;
  // Download করা অধ্যায় / offline cache: তালিকা local pack
  // থেকেই (filter/page/search সঙ্গে সঙ্গে), server refresh
  // পেছনে — সফল হলে তবেই বদলায়, fail হলে local-ই থাকে,
  // spinner/error/pagination আটকায় না (akter, ২০২৬-১২-২৫:
  // download সফল হলেও offline-এ CQ filter আর page 2 চলত না)।
  bool _localDisplay = false;
  String _refreshingKey = '';
  final Map<String, QuestionPageResult> _pageCache =
      <String, QuestionPageResult>{};
  final ScrollController _listScroll = ScrollController();
  // ওপরের compact bar দেখানো/লুকানো: শুধু এই notifier বদলালে
  // bar অংশটাই rebuild হয়, প্রশ্নের তালিকা নয় (scroll-এ
  // setState দিয়ে পুরো screen rebuild হলে পড়া আটকাত)।
  final ValueNotifier<bool> _barsVisible = ValueNotifier<bool>(true);
  double _lastScrollOffset = 0;
  double _scrollDeltaAccum = 0;
  bool _downloadingChapter = false;
  // Download popup: বিষয়/অধ্যায়ে ১০ সেকেন্ড থাকার পর একবারই,
  // 'পরে করব' দিলে ৩ দিন আর নয় (একই অবস্থায়)। Timer ছাড়া
  // আর কোনো কাজ নেই বলে slow হয় না।
  Timer? _downloadPromptTimer;
  int _downloadPromptTries = 0;
  int _chapterServerTotal = 0;
  int _localChapterCount = -1;
  String _localChapterCountSig = '';

  bool get _marksFilterActive =>
      _reaction.isNotEmpty || _priority.isNotEmpty || _minRating > 0;

  /// Local cache থেকে তালিকা: marks filter থাকলে, অথবা
  /// উপ-অধ্যায় filter আছে কিন্তু server-এ column এখনো নেই
  /// (SQL চালানো হয়নি) — তখন ভুল unfiltered তালিকা নয়,
  /// download/cache করা প্রশ্নেই filter হবে।
  bool get _localFilterActive =>
      _marksFilterActive ||
      (_subChapter.isNotEmpty &&
          !AuthController.instance.subChapterServerUsable);

  /// এই অধ্যায় download করা এবং local-এ প্রশ্ন সত্যিই আছে:
  /// তালিকা local-first হবে। Marker আছে কিন্তু local ফাঁকা
  /// হলে (cache হারানো) server পথেই যাবে।
  bool get _downloadedChapterLocal =>
      _chapter.isNotEmpty &&
      Store.instance.isChapterDownloaded(_classNo, _subject, _chapter) &&
      Store.instance.chapterQuestionCount(_classNo, _subject, _chapter) > 0;

  String get _filterSig =>
      '$_classNo|$_division|$_subject|$_chapter|$_subChapter|${(_types.toList()..sort()).join(',')}|$_search|${(_sources.toList()..sort()).join(',')}|${(_boardsSel.toList()..sort()).join(',')}|$_year|$_reaction|$_priority|$_minRating';

  /// দেখানোর তালিকা: সাধারণ filter-এ server পেজের ২৫টা;
  /// marks filter, download করা অধ্যায় (background refresh
  /// সফল না হওয়া পর্যন্ত) আর offline cache-এ local pack
  /// থেকে পেজ ধরে — সব filter-ই local engine-এ চলে।
  List<Question> get _displayQuestions {
    // Writing swap: ভুল type-এর প্রশ্ন এই chapter-এ নয়।
    bool writingOk(Question q) =>
        englishWritingChapterForStem(_chapter, q.stem) == _chapter ||
        !RegExp(r'paragraph|completing story|dialogue|e-?mail|graph|summary|formal letter|application|composition',
                caseSensitive: false)
            .hasMatch(_chapter);
    if (_localFilterActive || _localDisplay) {
      final List<Question> local = _filtered.where(writingOk).toList();
      final int page = clampQuestionPage(_page, local.length);
      final int start = (page - 1) * kQuestionsPerPage;
      if (start >= local.length) return <Question>[];
      final int end = start + kQuestionsPerPage > local.length
          ? local.length
          : start + kQuestionsPerPage;
      final List<Question> slice = local.sublist(start, end);
      return slice.length > _revealCount
          ? slice.sublist(0, _revealCount)
          : slice;
    }
    final List<Question> page = _pageQuestions.where(writingOk).toList();
    return page.length > _revealCount ? page.sublist(0, _revealCount) : page;
  }

  /// প্রথম ৫টা দেখিয়ে বাকিটা frame ধরে যোগ (render খরচ
  /// ভাগ হয়, scroll/layout jump নয় — ওপরেরগুলো স্থির থাকে)।
  void _startReveal() {
    // Local/offline তালিকার উত্তরও পেছনে prefetch।
    if (!widget.makeMode) {
      unawaited(fillCqAnswersFromPack(_displayQuestions));
    }
    _revealTimer?.cancel();
    _revealCount = 5;
    _revealTimer = Timer.periodic(const Duration(milliseconds: 50), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _revealCount += 10;
        if (_revealCount >= kQuestionsPerPage) {
          _revealCount = kQuestionsPerPage;
          t.cancel();
        }
      });
    });
  }

  /// পরের পেজ পেছনে prefetch (idle): Next চাপলেই সঙ্গে
  /// সঙ্গে cache থেকে আসবে। একবারই, একই filter-এ।
  Timer? _prefetchTimer;

  void _prefetchNextPage(String sig, int page, int total) {
    final int pages = questionPageCount(total);
    if (page >= pages) return;
    final String key = '$sig|${page + 1}';
    if (_pageCache.containsKey(key)) return;
    // সঙ্গে সঙ্গে নয়: বর্তমান পেজ পড়া/scroll স্থির হওয়ার পর,
    // আর cache-এ রাখলেও bank merge/notify নয় (দেখানোর সময়
    // _rememberServerPage merge করবে) — scroll-এর মাঝে
    // rebuild-ই আটকাত।
    _prefetchTimer?.cancel();
    _prefetchTimer = Timer(const Duration(seconds: 2), () {
      unawaited(() async {
        try {
          final QuestionPageResult r = await _fetchPageFromServer(page + 1);
          if (!mounted || sig != _filterSig) return;
          _pageCache[key] = r;
        } catch (_) {}
      }());
    });
  }

  int get _displayTotal {
    if (_localFilterActive || _localDisplay) return _filtered.length;
    return _total;
  }

  Future<QuestionPageResult> _fetchPageFromServer(int page,
      {int limit = kQuestionsPerPage}) {
    final override = questionPageFetcherOverride;
    if (override != null) {
      return override(
        classNo: _classNo,
        division: _division,
        subject: _subject,
        chapter: _chapter,
        sources: Set<String>.of(_sources),
        types: Set<String>.of(_types),
        boards: Set<String>.of(_boardsSel),
        year: _year,
        search: _search,
        page: page,
        subChapter: _subChapter,
      );
    }
    return AuthController.instance.fetchQuestionPage(
      classNo: _classNo,
      division: _division,
      subject: _subject,
      chapter: _chapter,
      sources: Set<String>.of(_sources),
      type: '',
      types: Set<String>.of(_types),
      boards: Set<String>.of(_boardsSel),
      year: _year,
      search: _search,
      page: page,
      subChapter: _subChapter,
      limit: limit,
    );
  }

  /// Server পেজ সফল হলে cache-এ রাখা + chapter মোট জানা।
  void _rememberServerPage(
      String cacheKey, String sig, QuestionPageResult result) {
    _pageCache[cacheKey] = result;
    // পেজের প্রশ্ন cache-এ মেশে: select করে সেট বানানো,
    // offline-এ আবার দেখা — দুটোই চলবে।
    if (result.questions.isNotEmpty) {
      // উত্তর আগেই পেছনে তুলে রাখা: "উত্তর দেখুন" চাপলেই
      // সঙ্গে সঙ্গে (Paragraph/CQ/short — akter, 2026-12-26)।
      if (!widget.makeMode) {
        unawaited(fillCqAnswersFromPack(result.questions));
      }
      // subjectPack নয়: পেজ দেখলেই পুরো বিষয় আবার encode
      // করে SharedPreferences-এ লেখা হতো (বড় বিষয়ে সেটাই
      // ধীর)। পেজের প্রশ্ন সাধারণ cache-এই থাকে — select
      // করে সেট বানানো/offline আবার দেখা দুটোই চলবে;
      // download করা বিষয় হলে Store নিজেই pack update করে।
      unawaited(Store.instance
          .mergeRemotePack(result.questions, Store.instance.tombstoneIds));
    }
    if (_filterSig == sig &&
        _types.isEmpty &&
        _search.isEmpty &&
        _boardsSel.isEmpty &&
        _year.isEmpty &&
        _subChapter.isEmpty) {
      _chapterServerTotal = result.total;
    }
  }

  /// Download করা অধ্যায়ের background server refresh: তালিকা
  /// local-ই দেখায়, spinner/error নেই, pagination আটকায় না।
  /// সফল + একই filter/page হলেই server পেজ বসে; fail হলে
  /// নীরবে local-ই থাকে (offline-এ এটাই আসল পথ)।
  void _refreshDownloadedInBackground(
      String sig, int page, int token, bool force) {
    final String cacheKey = '$sig|$page';
    if (!force && _refreshingKey == cacheKey) return;
    _refreshingKey = cacheKey;
    unawaited(() async {
      try {
        QuestionPageResult result;
        try {
          result = await _fetchPageFromServer(page);
        } catch (e) {
          // Session error-এ একবার retry (Q9-Q11 0/session bug):
          // token refresh হয়ে গেলে দ্বিতীয়বারেই আসে।
          if (e is PackDownloadException && e.kind == 'session') {
            result = await _fetchPageFromServer(page);
          } else {
            rethrow;
          }
        }
        if (!mounted) return;
        _rememberServerPage(cacheKey, sig, result);
        // Signature মিললেই (একই filter + একই page + সর্বশেষ
        // অনুরোধ) display বদলাবে; নাহলে শুধু cache-এ থাকবে।
        if (token == _loadToken && sig == _filterSig && page == _page) {
          setState(() {
            _page = result.page;
            _pageQuestions = result.questions;
            _total = result.total;
            _localDisplay = false;
            _loadingPage = false;
            _pageError = '';
          });
        }
      } catch (_) {
        // Offline/server fail: local তালিকাই চলবে, error নয়।
      } finally {
        if (_refreshingKey == cacheKey) _refreshingKey = '';
      }
    }());
  }

  Future<void> _loadPage(int page, {bool force = false}) async {
    // Download করা অধ্যায়ের pack file এখনো memory-তে না
    // উঠলে আগে তোলো (restart-এর পর offline-এর আসল পথ);
    // আগেই থাকলে সঙ্গে সঙ্গে ফেরত, কোনো অপেক্ষা নয়।
    if (_chapter.isNotEmpty &&
        Store.instance.isChapterDownloaded(_classNo, _subject, _chapter) &&
        Store.instance.chapterQuestionCount(_classNo, _subject, _chapter) ==
            0) {
      await Store.instance
          .ensureChapterPackLoaded(_classNo, _subject, _chapter);
      _localChapterCount = -1;
      if (!mounted) return;
    }
    // Download করা পুরো বিষয়ও lazy: বিষয়ের তালিকা খুললেই
    // pack file ওঠে, startup/Home-এ নয় (ANR gate)।
    if (_chapter.isEmpty &&
        Store.instance.isSubjectDownloaded(_classNo, _subject) &&
        !Store.instance.hasSubjectQuestions(_classNo, _subject)) {
      await Store.instance.ensureSubjectPackLoaded(_classNo, _subject);
      if (!mounted) return;
    }
    final String sig = _filterSig;
    if (_localFilterActive) {
      if (mounted) {
        setState(() {
          _page = clampQuestionPage(page, _filtered.length);
          _loadedSig = sig;
          _loadingPage = false;
          _pageError = '';
          _localDisplay = true;
        });
        _startReveal();
      }
      return;
    }
    final String cacheKey = '$sig|$page';
    if (!force && _pageCache.containsKey(cacheKey)) {
      final QuestionPageResult hit = _pageCache[cacheKey]!;
      _rememberServerPage(cacheKey, sig, hit);
      if (mounted) {
        setState(() {
          _page = hit.page;
          _pageQuestions = hit.questions;
          _total = hit.total;
          _loadedSig = sig;
          _loadingPage = false;
          _pageError = '';
          _localDisplay = false;
        });
        _startReveal();
        _prefetchNextPage(sig, hit.page, hit.total);
      }
      return;
    }
    final int token = ++_loadToken;
    if (_downloadedChapterLocal) {
      // Local-first: filter/page/search সঙ্গে সঙ্গে local pack
      // থেকে; server refresh পেছনে, সফল হলেই বদলাবে।
      if (mounted) {
        setState(() {
          _page = clampQuestionPage(page, _filtered.length);
          _loadedSig = sig;
          _loadingPage = false;
          _pageError = '';
          _localDisplay = true;
        });
      }
      _refreshDownloadedInBackground(sig, _page, token, force);
      return;
    }
    if (mounted) {
      setState(() {
        _loadingPage = true;
        _pageError = '';
      });
    }
    try {
      // একবারই পুরো পেজ fetch; প্রথম ৫টা _startReveal দিয়ে
      // সঙ্গে সঙ্গে দেখায়, বাকি frame ধরে যোগ হয়। আগে chunk
      // ৫ + পুরো ২৫ + prefetch ২৫ = ৩ fetch হতো।
      final QuestionPageResult result = await _fetchPageFromServer(page);
      if (!mounted || token != _loadToken) return;
      _rememberServerPage(cacheKey, sig, result);
      setState(() {
        _page = result.page;
        _pageQuestions = result.questions;
        _total = result.total;
        _loadedSig = sig;
        _loadingPage = false;
        _pageError = '';
        _localDisplay = false;
      });
      _startReveal();
      _prefetchNextPage(sig, result.page, result.total);
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      if (e is PackDownloadException && e.kind == 'subchapter') {
        // SQL চালানো হয়নি: server filter হবে না, local
        // cache-এর প্রশ্নে filter করে দেখাও (error নয়)।
        _loadedSig = '';
        unawaited(_loadPage(page));
        return;
      }
      // Offline fallback (akter, ২০২৬-১২-২৫): পুরনো server
      // পেজ/মোট ধরে রাখা নয় — stale মুছে cache-এর প্রশ্নই
      // সব page/filter-এ চলবে। Cache-এ প্রশ্ন থাকলে error
      // banner-ও নয়; ফাঁকা হলেই plain বার্তা।
      final int localTotal = _filtered.length;
      _barsVisible.value = true;
      setState(() {
        _loadingPage = false;
        _loadedSig = sig;
        _pageQuestions = <Question>[];
        _total = 0;
        _page = clampQuestionPage(page, localTotal);
        _localDisplay = localTotal > 0;
        _pageError = localTotal > 0
            ? ''
            : e is PackDownloadException && e.kind == 'session'
                ? tr(
                    'লগইন session-এর সমস্যায় প্রশ্ন load হয়নি। ইন্টারনেট দেখে আবার চেষ্টা করো; আবার চেষ্টা করলেই session নিজে ঠিক হয়ে যাবে।',
                    'Questions did not load because of a login session problem. Check internet and retry; retrying refreshes the session automatically.')
                : tr(
                    'প্রশ্ন load হয়নি — ইন্টারনেট বা সার্ভার ধীর হতে পারে। নিচে টেনে refresh করো বা আবার চেষ্টা করো।',
                    'Questions did not load — internet or server may be slow. Pull down to refresh or try again.');
      });
    }
  }

  void _onListScroll() {
    if (!_listScroll.hasClients) return;
    final double offset = _listScroll.offset;
    final double delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;
    if (offset <= 8) {
      _scrollDeltaAccum = 0;
    } else if ((delta > 0) != (_scrollDeltaAccum > 0)) {
      // দিক বদলালে আগের জমা বাদ — উল্টো দিকে একটু
      // scroll করলেই bar ফিরবে/লুকাবে।
      _scrollDeltaAccum = delta;
    } else {
      _scrollDeltaAccum += delta;
    }
    final bool next = nextQuestionBarsVisible(
      visible: _barsVisible.value,
      offset: offset,
      accumulatedDelta: _scrollDeltaAccum,
    );
    if (next != _barsVisible.value) {
      _barsVisible.value = next;
      _scrollDeltaAccum = 0;
    }
  }

  void _goToPage(int page) {
    final int target = clampQuestionPage(page, _displayTotal);
    if (target == _page && _pageQuestions.isNotEmpty) return;
    // নতুন পেজ একদম ওপর থেকে, bar-ও দেখা যাবে।
    _barsVisible.value = true;
    _scrollDeltaAccum = 0;
    _lastScrollOffset = 0;
    if (_listScroll.hasClients) {
      _listScroll.jumpTo(0);
    }
    unawaited(_loadPage(target));
  }

  int _localCountForChapter() {
    final String sig =
        '$_classNo|$_subject|$_chapter|${Store.instance.dataVersion.value}';
    if (_localChapterCount >= 0 && sig == _localChapterCountSig) {
      return _localChapterCount;
    }
    final int inMemory =
        Store.instance.chapterQuestionCount(_classNo, _subject, _chapter);
    final int stored =
        Store.instance.chapterPackStoredCount(_classNo, _subject, _chapter);
    final int n = inMemory > stored ? inMemory : stored;
    _localChapterCount = n;
    _localChapterCountSig = sig;
    return n;
  }

  void _scheduleDownloadPrompt() {
    _downloadPromptTimer?.cancel();
    _downloadPromptTimer =
        Timer(const Duration(seconds: 10), _maybeShowDownloadPrompt);
  }

  Future<void> _maybeShowDownloadPrompt() async {
    if (!mounted || _chapter.isEmpty || _downloadingChapter) return;
    // প্রশ্ন বানানোতে modal নয় (2026-12-28-bv): checkbox
    // tap-এর মাঝে dialog এসে tap খেয়ে ফেলত নীরবে।
    // Download bar-ই non-modal offer দেখায়।
    if (widget.makeMode ||
        Store.instance.selectedCountFor(_classNo, _subject) > 0) {
      return;
    }
    if (_pageError.isNotEmpty) return; // offline-এ popup নয়
    final bool downloaded =
        Store.instance.isChapterDownloaded(_classNo, _subject, _chapter);
    if (downloaded && _chapterServerTotal == 0) {
      // Update আছে কিনা এখনো জানা যায়নি — আর দুবার দেখো।
      if (_downloadPromptTries < 2) {
        _downloadPromptTries++;
        _scheduleDownloadPrompt();
      }
      return;
    }
    final String state = chapterDownloadState(
      downloaded: downloaded,
      serverTotal: _chapterServerTotal,
      localCount: downloaded ? _localCountForChapter() : 0,
    );
    if (state.isEmpty || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final String dismissKey =
        'examelia_dl_prompt_v1_$_classNo|$_subject|$_chapter|$state|$_chapterServerTotal';
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final int last = prefs.getInt(dismissKey) ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - last <
          const Duration(days: 3).inMilliseconds) {
        return;
      }
    } catch (_) {}
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final bool update = state == 'update';
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        icon: Icon(update ? Icons.system_update_alt : Icons.download_outlined,
            size: 36, color: kPrimary),
        title: Text(update
            ? tr('প্রশ্ন আপডেট করা হয়েছে, আবার ডাউনলোড করে নিন',
                'Questions have been updated, download them again')
            : tr('অফলাইনে দেখতে হলে ডাউনলোড করুন', 'Download to view offline')),
        content: Text(update
            ? tr(
                'এই অধ্যায়ে নতুন প্রশ্ন এসেছে। ডাউনলোড করলে শুধু নতুনগুলো আগেরগুলোর সঙ্গে মিশে যাবে, পুরনোগুলো থাকবে।',
                'New questions were added to this chapter. Downloading merges only the new ones with what you already have.')
            : tr(
                'এই অধ্যায়টা ডাউনলোড করে রাখলে ইন্টারনেট ছাড়াও সব প্রশ্ন দেখতে পারবে।',
                'Download this chapter and every question will work without internet.')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('পরে করব', 'Later')),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text(update
                ? tr('আপডেট ডাউনলোড করুন', 'Download update')
                : tr('ডাউনলোড করুন', 'Download')),
          ),
        ],
      ),
    );
    if (go == true) {
      await _downloadChapter();
    } else {
      // 'পরে করব'/বাইরে tap — ৩ দিন আর বিরক্ত নয়।
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setInt(dismissKey, DateTime.now().millisecondsSinceEpoch);
      } catch (_) {}
    }
  }

  /// অধ্যায় download: তালিকার ওপরের বাটন, percentসহ।
  /// শুধু এই অধ্যায় নামে, পুরো বিষয় নয়।
  Future<void> _downloadChapter() async {
    if (_chapter.isEmpty || _downloadingChapter) return;
    setState(() => _downloadingChapter = true);
    try {
      final int n = await AuthController.instance.downloadChapter(
        _classNo,
        _subject,
        _chapter,
        division: _division,
      );
      // Chapter download-এ grammar নিয়মও একসঙ্গে (akter,
      // ২০২৬-১২-২৫): প্রশ্ন+উত্তর আগের মতোই, নিয়ম pack
      // cache-এ ভরে offline চলবে। Pack না থাকলে/ভাঙলে
      // chapter download fail হবে না।
      if (_subject.toLowerCase().contains('english')) {
        try {
          final String? json =
              await downloadGrammarRulesPack(_classNo, _subject)
                  .timeout(const Duration(seconds: 25));
          if (json != null && json.isNotEmpty) {
            final SharedPreferences prefs =
                await SharedPreferences.getInstance();
            await prefs.setString(
                grammarRulesCacheKey(_classNo, _subject), json);
          }
        } catch (_) {}
      }
      if (!mounted) return;
      // Download শেষ: পুরনো server পেজ cache বাদ, তালিকা
      // এখন local pack থেকেই (offline filter/page চলবে)।
      _pageCache.clear();
      _localChapterCount = -1;
      _chapterServerTotal = n;
      unawaited(_loadPage(_page, force: true));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n > 0
            ? tr(
                'অধ্যায় download হয়েছে ✓ (${numStr(n)}টি প্রশ্ন) — এখন offline-এও চলবে',
                'Chapter downloaded ✓ ($n questions) — works offline now')
            : tr('এই অধ্যায়ে download করার মতো প্রশ্ন পাওয়া যায়নি',
                'No questions found to download in this chapter')),
      ));
    } catch (e) {
      if (!mounted) return;
      // আংশিক (x/y) বা disk-এ সেভ ব্যর্থ: সফল বলা নয়,
      // কতটা এসেছে সেটাই সৎভাবে দেখানো।
      final String counts = e is PackDownloadException &&
              (e.kind == 'partial' || e.kind == 'save')
          ? e.detail
          : '';
      final List<String> countAndCode = counts.split('|');
      final List<String> xy = countAndCode.first.split('/');
      final String saveCode = countAndCode.length > 1 ? countAndCode[1] : '';
      final String have =
          xy.length == 2 ? numStr(int.tryParse(xy[0]) ?? 0) : '';
      final String want =
          xy.length == 2 ? numStr(int.tryParse(xy[1]) ?? 0) : '';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e is PackDownloadException && e.kind == 'partial'
            ? tr(
                'আংশিক download হয়েছে: $have/$wantটি প্রশ্ন এসেছে — পুরোটা হয়নি, আবার চেষ্টা করো।',
                'Partial download: $have/$want questions arrived — not complete, please retry.')
            : e is PackDownloadException && e.kind == 'save'
                ? tr(
                    'প্রশ্ন এসেছে ($have/$want) কিন্তু ফোনে সেভ হয়নি — আবার চেষ্টা করো। ($saveCode)',
                    'Questions arrived ($have/$want) but could not be saved on the phone — please retry. ($saveCode)')
                : e is PackDownloadException && e.kind == 'session'
                    ? tr(
                        'লগইন session-এর সমস্যায় download হয়নি। আবার চেষ্টা করলেই session নিজে ঠিক হয়ে যাবে।',
                        'Download failed because of a login session problem. Log out, log in again and retry.')
                    : tr(
                        'অধ্যায় download হয়নি — আবার চেষ্টা করো। (${e is PackDownloadException ? '${e.kind} ${e.detail}' : e.runtimeType})',
                        'Chapter download failed — retry. (${e is PackDownloadException ? '${e.kind} ${e.detail}' : e.runtimeType})')),
      ));
    } finally {
      if (mounted) setState(() => _downloadingChapter = false);
    }
  }

  /// ওপরে অধ্যায় download সারি: প্রশ্ন load হওয়ার পর তালিকার
  /// ওপরেই থাকে (Practice + প্রশ্ন বানানো দুটোতেই)।
  Widget _chapterDownloadBar() {
    if (_chapter.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            tr('Offline-এর জন্য অধ্যায় বেছে ওই অধ্যায়টাই download করো (বিষয় ধরে download নেই)।',
                'For offline, pick a chapter and download just that chapter.'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
        ),
      );
    }
    final bool downloaded =
        Store.instance.isChapterDownloaded(_classNo, _subject, _chapter);
    final int localCount = downloaded ? _localCountForChapter() : 0;
    final String dlState = chapterDownloadState(
      downloaded: downloaded,
      serverTotal: _chapterServerTotal,
      localCount: localCount,
    );
    // নতুন প্রশ্ন যোগ হলে চোখে পড়া রঙিন notice
    // (akter, 2026-12-26) — ছোট ধূসর লেখা চোখে পড়ত না।
    if (dlState == 'update' && !_downloadingChapter) {
      final int newCount =
          (_chapterServerTotal - localCount).clamp(0, _chapterServerTotal);
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: kAmberSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: kAmber, width: 1.8),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.new_releases, color: kAmber, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                        tr('নতুন প্রশ্ন যোগ হয়েছে! (${numStr(newCount)}টি)',
                            'New questions added! ($newCount)'),
                        style: TextStyle(
                            color: kInk,
                            fontSize: 16,
                            fontWeight: FontWeight.w900)),
                    Text(
                        tr('আবার download করলে নতুনগুলোও পেয়ে যাবে।',
                            'Download again to get the new ones too.'),
                        style: TextStyle(color: kMuted, fontSize: 12.5)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _downloadChapter,
                icon: const Icon(Icons.download, size: 18),
                label: Text(tr('আবার download করো', 'Download again')),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              // Download করা থাকলে count সবসময় দেখাবে
              // (akter, ২০২৬-১২-২৫): কয়টা প্রশ্ন offline আছে
              // সেটা না দেখলে download হয়েছে কিনা বোঝা যেত না।
              dlState == 'update'
                  ? tr(
                      'download করা ✓ · ${numStr(localCount)}টি প্রশ্ন · নতুন প্রশ্ন যোগ হয়েছে (${numStr((_chapterServerTotal - localCount).clamp(0, _chapterServerTotal))}টি) — আপডেট ডাউনলোড করুন',
                      'Downloaded ✓ · $localCount questions · new questions added (${(_chapterServerTotal - localCount).clamp(0, _chapterServerTotal)}) — download the update')
                  : downloaded
                      ? tr(
                          'download করা ✓ · ${numStr(localCount)}টি প্রশ্ন · offline চলবে',
                          'Downloaded ✓ · $localCount questions · works offline')
                      : tr('অফলাইনে দেখতে হলে ডাউনলোড করুন',
                          'Download to view offline'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
          ),
          const SizedBox(width: 6),
          if (DownloadEngine.instance
                  .jobById(
                      AuthController.chapterJobId(_classNo, _subject, _chapter))
                  ?.state ==
              DownloadJobState.waitingNetwork)
            Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Text(
                tr('Internet নেই — এলে নিজে নিজেই বাকিটা নামবে',
                    'No internet — resumes automatically'),
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 11.5),
              ),
              IconButton(
                tooltip: tr('এখনই চেষ্টা করো', 'Try now'),
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: () => DownloadEngine.instance.resume(
                    AuthController.chapterJobId(_classNo, _subject, _chapter)),
              ),
            ])
          else if (_downloadingChapter ||
              (DownloadEngine.instance
                      .jobById(AuthController.chapterJobId(
                          _classNo, _subject, _chapter))
                      ?.isRunning ??
                  false))
            ValueListenableBuilder<(int, int)>(
              valueListenable: AuthController.instance.packProgress,
              builder: (BuildContext c, (int, int) pr, Widget? _) {
                final int pct =
                    pr.$2 > 0 ? (pr.$1 * 100 ~/ pr.$2).clamp(0, 100) : 0;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 64,
                      child: LinearProgressIndicator(
                          value: pr.$2 > 0 ? pct / 100 : null, minHeight: 6),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      pr.$2 > 0
                          ? tr(
                              '${numStr(pct)}% · ${numStr(pr.$1)}/${numStr(pr.$2)}',
                              '$pct% · ${pr.$1}/${pr.$2}')
                          : tr('download হচ্ছে…', 'Downloading…'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 11.5),
                    ),
                  ],
                );
              },
            )
          else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              onPressed: _downloadChapter,
              icon: Icon(
                  downloaded
                      ? Icons.download_done_outlined
                      : Icons.download_outlined,
                  size: 16),
              label: Text(dlState == 'update'
                  ? tr('আপডেট ডাউনলোড করুন', 'Download update')
                  : tr('ডাউনলোড করুন', 'Download')),
            ),
        ],
      ),
    );
  }

  /// নিচে pagination এক লাইনে, ছোট করে একদম নিচে
  /// (akter, ২০২৬-১২-২৪): < যতগুলো নম্বর ধরে ততগুলো …
  /// শেষ পেজ >। Page/Go input নেই — নম্বরেই পেজ বদলায়।
  /// নম্বর কখনো দ্বিতীয় লাইনে নামে না; width অনুযায়ী
  /// সংখ্যা বাড়ে/কমে।
  Widget _paginationBar() {
    final int totalPages = questionPageCount(_displayTotal);
    if (totalPages <= 1) return const SizedBox.shrink();
    Widget pageBtn(String label, int? target, {bool active = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: active ? kPrimary : null,
            foregroundColor: active ? kOnPrimary : kPrimary,
            side: BorderSide(color: active ? kPrimary : kBorder),
            minimumSize: const Size(28, 32),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          // Background refresh/server load চললেও pagination
          // বন্ধ নয়: নতুন tap-ই সর্বশেষ অনুরোধ (token)।
          onPressed: target == null ? null : () => _goToPage(target),
          child: Text(label,
              maxLines: 1,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final int slots = paginationSlotsForWidth(constraints.maxWidth);
            final Widget numberRow = Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                pageBtn('<', _page > 1 ? _page - 1 : null),
                for (final int? n
                    in paginationWindow(_page, totalPages, slots: slots))
                  if (n == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 2),
                      child: Text('…', maxLines: 1),
                    )
                  else
                    pageBtn(numStr(n), n, active: n == _page),
                pageBtn('>', _page < totalPages ? _page + 1 : null),
              ],
            );
            // সরু ফোনেও এক লাইন: FittedBox শুধু নিরাপত্তা,
            // slots হিসাবেই ধরার কথা।
            return FittedBox(fit: BoxFit.scaleDown, child: numberRow);
          },
        ),
      ),
    );
  }

  /// Filter/source ফল cache: background sync বা rebuild হলেই
  /// ৭৫ হাজার প্রশ্ন আবার scan হবে না; filter বা data বদলালেই
  /// নতুন হিসাব হবে।
  List<Question>? _cachedFiltered;
  String _cachedFilteredSig = '';
  List<String>? _cachedSources;
  String _cachedSourcesSig = '';
  // Filter panel-এর বোর্ড/সাল/অধ্যায় count cache: panel-এর
  // প্রতি chip tap-এ পুরো বিষয় আবার scan হতো (বড় বিষয়ে
  // ~৯ হাজার প্রশ্ন) — প্রশ্ন বানানোতে filter-ই স্লো লাগত।
  String _filterCountsSig = '';
  String _pendingCountsSig = '';
  Map<String, int> _boardCountCache = <String, int>{};
  Map<String, int> _yearCountCache = <String, int>{};
  Map<String, int> _chapterCountCache = <String, int>{};

  @override
  void dispose() {
    _searchTimer?.cancel();
    _revealTimer?.cancel();
    _downloadPromptTimer?.cancel();
    _searchCtl.dispose();
    _listScroll.removeListener(_onListScroll);
    _listScroll.dispose();
    _barsVisible.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _classNo = widget.classNo;
    _division = widget.division;
    _subject = widget.subject;
    _englishVersion = subjectInVersion(_subject, englishVersion: true) &&
        !subjectInVersion(_subject, englishVersion: false);
    _chapter = widget.chapter;
    _sources.addAll(_defaultSources());
    _listScroll.addListener(_onListScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadPage(1));
    });
    _scheduleDownloadPrompt();
  }

  /// উৎসের তালিকা: data.dart-এর উৎস + এই বিষয়ের প্রশ্নে থাকা
  /// নতুন উৎস (database-এ নতুন বই উঠলে build ছাড়াই দেখা যাবে)।
  /// Default source: বাংলা বইয়ে English Version filter বন্ধ
  /// থাকে (EV প্রশ্ন আলাদা tile-এ); filter চালু করলে এখানেও
  /// দেখা যাবে। English Version tile-এ default চালু।
  List<String> _defaultSources() {
    final List<String> all = _sourceOptions();
    if (!isEnglishVersionSubject(_subject)) {
      all.remove('english_version');
    }
    // ক্লাস ১-৮-এ School/College disabled — default-এও
    // selected থাকবে না (akter, ২০২৬-১২-২৫)।
    all.removeWhere((String s) => sourceFilterDisabled(_classNo, s));
    return all;
  }

  List<String> _sourceOptions() {
    // dataVersion sig-তে নয়: প্রতি page merge-এ cached subject
    // প্রশ্ন আবার scan করে source options বানানো হতো।
    final String sig = '$_classNo|$_division|$_subject';
    if (_cachedSources != null && sig == _cachedSourcesSig) {
      return List<String>.of(_cachedSources!);
    }
    final List<String> result = _computeSourceOptions();
    _cachedSources = result;
    _cachedSourcesSig = sig;
    return List<String>.of(result);
  }

  List<String> _computeSourceOptions() {
    final List<String> result =
        List<String>.of(sourcesForSubject(_classNo, _subject));
    // HSC বিষয়ের ভেতরে Admission প্রশ্নের আলাদা source filter;
    // Admission-এর আলাদা বই/tile নেই (akter, ২০২৬-১২-১৯)।
    if (_classNo == 11 && !result.contains('admission')) {
      result.add('admission');
    }
    // English Version filter-এও থাকবে (akter, ২০২৬-১২-১৯)।
    if ((englishVersionName(_subject) != null ||
            isEnglishVersionSubject(_subject)) &&
        !result.contains('english_version')) {
      result.add('english_version');
    }
    for (final Question e
        in Store.instance.questionsForSubject(_classNo, _subject)) {
      if (!subjectMatchesInClass(e.classNo, e.subject, _classNo,
          banglaSubjectForEnglishVersion(_subject) ?? _subject)) {
        continue;
      }
      // Admission প্রশ্নের আসল source (book/general) filter-এ নয়,
      // ওগুলো একটাই 'Admission প্রশ্ন' filter-এ আসে।
      if (_classNo == 11 && normalizeClassNo(e.classNo) == 13) continue;
      if (_classNo > 8 &&
          !subjectVisibleInDivision(
              _classNo, e.subject, e.division, _division)) {
        continue;
      }
      // English 1st/2nd: textbook-internal source filter-এও
      // আসবে না (akter, ২০২৬-১২-২৫)।
      if (isEnglishPaperSubject(_classNo, _subject) &&
          isTextbookInternalSource(e.source)) {
        continue;
      }
      if (e.source.isNotEmpty && !result.contains(e.source)) {
        result.add(e.source);
      }
    }
    // English 1st (SSC/HSC/Admission): textbook option-ই
    // থাকবে না — disabled নয়, অনুপস্থিত (akter, ২০২৬-১২-২৫)।
    if (isEnglishFirstPaperSubject(_classNo, _subject)) {
      result.removeWhere(isTextbookInternalSource);
    }
    return result;
  }

  List<Question> get _filtered {
    final String sig =
        '$_classNo|$_division|$_subject|$_chapter|$_subChapter|${(_types.toList()..sort()).join(',')}|$_search|${_sources.join(',')}|${_boardsSel.join(',')}|$_year|$_reaction|$_priority|$_minRating|${Store.instance.dataVersion.value}';
    if (_cachedFiltered != null && sig == _cachedFilteredSig) {
      return _cachedFiltered!;
    }
    final List<Question> result = _computeFiltered();
    _cachedFiltered = result;
    _cachedFilteredSig = sig;
    return result;
  }

  List<Question> _computeFiltered() {
    final String q = _search.trim().toLowerCase();
    // শুধু এই বিষয়ের প্রশ্ন scan হয় (index), পুরো ৭৫ হাজার নয়:
    // chapter tap-এ সঙ্গে সঙ্গে cache-এর প্রশ্ন দেখা যায়।
    return Store.instance
        .questionsForSubject(_classNo, _subject)
        .where((Question e) {
      final bool isAdmissionInHsc =
          _classNo == 11 && normalizeClassNo(e.classNo) == 13;
      if (_classNo > 8 &&
          !isAdmissionInHsc &&
          !subjectVisibleInDivision(
              _classNo, e.subject, e.division, _division)) {
        return false;
      }
      final bool evQ =
          questionIsEnglishVersion(e.subject, e.sourceLabel, e.division);
      if (isEnglishVersionSubject(_subject)) {
        // English Version tile-এর ভেতরে শুধু EV প্রশ্ন।
        if (!questionMatchesSubject(e, _classNo, _subject)) return false;
      } else {
        if (!subjectMatchesInClass(e.classNo, e.subject, _classNo, _subject)) {
          return false;
        }
        // বাংলা বইয়ে EV প্রশ্ন শুধু English Version filter চালু থাকলে।
        if (evQ && !_sources.contains('english_version')) return false;
      }
      if (evQ && !_sources.contains('english_version')) return false;
      if (!chapterMatches(e.chapter, _chapter)) return false;
      if (!subChapterMatches(e.subChapter, _subChapter)) return false;
      if (isEnglishPaperSubject(_classNo, _subject) &&
          isTextbookInternalSource(e.source)) {
        return false;
      }
      if (!_sources.contains(isAdmissionInHsc ? 'admission' : e.source)) {
        return false;
      }
      if (_types.isNotEmpty && !_types.contains(e.type)) return false;
      if (_boardsSel.isNotEmpty &&
          (e.source != 'board' || !_boardsSel.contains(e.board))) {
        return false;
      }
      if (_year.isNotEmpty && e.year != _year) return false;
      if (_reaction.isNotEmpty && Store.instance.reactions[e.id] != _reaction) {
        return false;
      }
      if (_priority.isNotEmpty &&
          Store.instance.priorities[e.id] != _priority) {
        return false;
      }
      if (_minRating > 0 && (Store.instance.ratings[e.id] ?? 0) < _minRating) {
        return false;
      }
      if (q.isNotEmpty && !containsFolded(e.stem, q)) return false;
      return true;
    }).toList();
  }

  List<String> get _versionSubjects =>
      subjectsForVersion(Store.instance.subjectsWithRemote(_classNo, _division),
          englishVersion: _englishVersion);

  void _setVersion(bool englishVersion) {
    setState(() {
      _englishVersion = englishVersion;
      final String? counterpart =
          versionCounterpart(_subject, englishVersion: englishVersion);
      final List<String> subs = _versionSubjects;
      _subject = (counterpart != null && subs.contains(counterpart))
          ? counterpart
          : (subs.isEmpty ? _subject : subs.first);
      _chapter = '';
      _subChapter = '';
      _sources
        ..clear()
        ..addAll(_defaultSources());
    });
  }

  void _setClass(int c) {
    setState(() {
      _classNo = c;
      if (c <= 8) _division = '';
      if (c > 8 && _division.isEmpty) _division = divisions.first;
      final List<String> subs = _versionSubjects;
      if (!subs.contains(_subject)) _subject = subs.first;
      _sources
        ..clear()
        ..addAll(_defaultSources());
      _chapter = '';
      _subChapter = '';
      _boardsSel.clear();
      _year = '';
    });
  }

  void _setDivision(String d) {
    setState(() {
      _division = d;
      final List<String> subs = _versionSubjects;
      if (!subs.contains(_subject)) _subject = subs.first;
      _chapter = '';
      _subChapter = '';
      _sources
        ..clear()
        ..addAll(_defaultSources());
    });
  }

  int get _activeFilterCount {
    int n = 0;
    if (_chapter.isNotEmpty) n++;
    if (_subChapter.isNotEmpty) n++;
    if (_sources.length != _defaultSources().length ||
        !_sources.containsAll(_defaultSources())) n++;
    n += _boardsSel.length;
    if (_year.isNotEmpty) n++;
    if (_types.isNotEmpty) n++;
    if (_reaction.isNotEmpty) n++;
    if (_priority.isNotEmpty) n++;
    if (_minRating > 0) n++;
    return n;
  }

  void _clearFilters() {
    _chapter = '';
    _subChapter = '';
    _sources
      ..clear()
      ..addAll(_defaultSources());
    _boardsSel.clear();
    _year = '';
    _types.clear();
    _reaction = '';
    _priority = '';
    _minRating = 0;
    _search = '';
    _searchCtl.clear();
  }

  String _boardName(String b) => _classNo == 13
      ? b
      : b == 'আলিম'
          ? tr('মাদ্রাসা বোর্ড (আলিম)', 'Madrasa Board (Alim)')
          : boardTitle(b);

  Widget _filterPanel(StateSetter refresh) {
    final List<String> subs = _versionSubjects;
    // SSC/HSC English: filter-এ শুধু new-pattern Q-slot
    // (akter, 2026-12-26)। অন্য জায়গায় পুরো chapter তালিকা।
    final List<String> allChapters =
        Store.instance.chaptersWithRemote(_subject, _classNo);
    final List<String> patternChapters =
        englishPatternChapters(_classNo, _subject, allChapters);
    final List<String> chapters = <String>[
      // বাছাই করা chapter তালিকায় না থাকলেও filter-এ
      // দেখাবে ও select থাকবে (section tap-এ খোলা chapter)।
      if (_chapter.isNotEmpty &&
          !(patternChapters.isNotEmpty ? patternChapters : allChapters)
              .contains(_chapter))
        _chapter,
      ...(patternChapters.isNotEmpty ? patternChapters : allChapters),
    ];
    // বোর্ড/সাল/অধ্যায়ের সংখ্যা একবার scan করে cache — chip
    // tap-এ panel rebuild হলেও আবার scan নয়; class/division/
    // subject/data বদলালেই নতুন হিসাব।
    final String countsSig =
        '$_classNo|$_division|$_subject|${Store.instance.dataVersion.value}';
    if (countsSig != _filterCountsSig && countsSig != _pendingCountsSig) {
      // cc: class/division chip tap instant — পুরো বিষয় scan
      // tap-এর frame-এ নয়, frame আঁকার পর background-এ।
      // ততক্ষণ taxonomy count-ই দেখায়, scan শেষে refresh।
      _pendingCountsSig = countsSig;
      _chapterCountCache = <String, int>{
        ...Store.instance.chapterTaxonomyCounts(_classNo, _subject),
      };
      unawaited(
          AuthController.instance.ensureChapterTaxonomy(_classNo, _subject));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pendingCountsSig != countsSig) return;
        final Map<String, int> board = <String, int>{};
        final Map<String, int> year = <String, int>{};
        final Map<String, int> chapter = <String, int>{
          ...Store.instance.chapterTaxonomyCounts(_classNo, _subject),
        };
        for (final Question e
            in Store.instance.questionsForSubject(_classNo, _subject)) {
          if (e.subject != _subject) continue;
          if (_classNo > 8 &&
              !subjectVisibleInDivision(
                  _classNo, e.subject, e.division, _division)) {
            continue;
          }
          chapter[e.chapter] = (chapter[e.chapter] ?? 0) + 1;
          if (e.source == 'board') {
            if (e.board.isNotEmpty) board[e.board] = (board[e.board] ?? 0) + 1;
            if (e.year.isNotEmpty) year[e.year] = (year[e.year] ?? 0) + 1;
          }
        }
        if (!mounted || _pendingCountsSig != countsSig) return;
        _filterCountsSig = countsSig;
        _pendingCountsSig = '';
        _boardCountCache = board;
        _yearCountCache = year;
        _chapterCountCache = chapter;
        try { refresh(() {}); } catch (_) {}
      });
    }
    final Map<String, int> boardCount = _boardCountCache;
    final Map<String, int> yearCount = _yearCountCache;
    final Map<String, int> chapterCount = _chapterCountCache;
    final List<String> years = yearCount.keys.toList()
      ..sort((String a, String b) => b.compareTo(a));

    Widget chip(String label, bool on, VoidCallback tap) {
      return ChoiceChip(
        label: Text(label),
        selected: on,
        selectedColor: kPrimary,
        labelStyle: TextStyle(color: on ? kOnPrimary : kPrimary),
        backgroundColor: kSurface,
        side: BorderSide(color: kBorder),
        onSelected: (_) => refresh(() => setState(tap)),
      );
    }

    Widget section(String id, IconData icon, String title, String summary,
        List<Widget> children) {
      final bool open = _openSections.contains(id);
      return Container(
        margin: const EdgeInsets.only(top: 10),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: open ? kPrimary : kBorder),
        ),
        child: Column(
          children: <Widget>[
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => refresh(() {
                if (open) {
                  _openSections.remove(id);
                } else {
                  _openSections.add(id);
                }
              }),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
                  children: <Widget>[
                    Icon(icon, color: kPrimary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(title,
                          style: TextStyle(
                              fontWeight: FontWeight.w800, color: kPrimary)),
                    ),
                    if (summary.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: kAmberSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(summary,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: kPrimary)),
                      ),
                    Icon(open ? Icons.expand_less : Icons.expand_more,
                        color: kMuted),
                  ],
                ),
              ),
            ),
            if (open)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
          ],
        ),
      );
    }

    Widget checkRow(String label, int? count, bool on, VoidCallback tap,
        {bool disabled = false}) {
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: disabled ? null : () => refresh(() => setState(tap)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          child: Row(
            children: <Widget>[
              Icon(on ? Icons.check_circle : Icons.circle_outlined,
                  color: disabled
                      ? kMuted.withValues(alpha: 0.45)
                      : on
                          ? kPrimary
                          : kMuted,
                  size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                        color: disabled
                            ? kMuted.withValues(alpha: 0.55)
                            : on
                                ? kPrimary
                                : null)),
              ),
              if (count != null)
                Text(numStr(count),
                    style: TextStyle(color: kMuted, fontSize: 12)),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.tune, color: kPrimary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(tr('ফিল্টার', 'Filter'),
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: kPrimary)),
              ),
              if (_activeFilterCount > 0)
                TextButton(
                  onPressed: () => refresh(() => setState(_clearFilters)),
                  child: Text(tr('সব মুছুন', 'Clear all')),
                ),
            ],
          ),
          Text(
              tr('মোট ${numStr(_displayTotal)}টি প্রশ্ন',
                  'Total ${numStr(_displayTotal)} questions'),
              style: TextStyle(color: kMuted, fontSize: 13)),
          SectionTitle(tr('ক্লাস', 'Class')),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: classOptions
                .map((int c) =>
                    chip(classShortLabel(c), _classNo == c, () => _setClass(c)))
                .toList(),
          ),
          if (_classNo > 8) ...<Widget>[
            SectionTitle(tr('বিভাগ', 'Division')),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: divisions
                  .map((String d) => chip(
                      divisionLabel(d), _division == d, () => _setDivision(d)))
                  .toList(),
            ),
          ],
          SectionTitle(tr('বিষয়', 'Subject')),
          VersionMenu(
            englishVersion: _englishVersion,
            onChanged: (bool v) {
              _setVersion(v);
              refresh(() {});
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey<String>('subject-$_subject'),
            initialValue: subs.contains(_subject)
                ? _subject
                : (subs.isEmpty ? null : subs.first),
            items: subs
                .map((String s) =>
                    DropdownMenuItem<String>(value: s, child: Text(s)))
                .toList(),
            onChanged: (String? v) {
              if (v == null) return;
              refresh(() => setState(() {
                    _subject = v;
                    _chapter = '';
                    _subChapter = '';
                    _sources
                      ..clear()
                      ..addAll(_defaultSources());
                  }));
            },
          ),
          section(
            'chapter',
            Icons.menu_book_outlined,
            tr('অধ্যায়', 'Chapter'),
            _chapter.isEmpty ? '' : numStr(1),
            <Widget>[
              checkRow(tr('সব অধ্যায়', 'All chapters'), null, _chapter.isEmpty,
                  () {
                _chapter = '';
                _subChapter = '';
              }),
              ...chapters.map((String ch) => checkRow(
                      ch,
                      chapterCount[ch] ?? 0,
                      _chapter == ch, () {
                    _chapter = ch;
                    _subChapter = '';
                  })),
            ],
          ),
          if (_chapter.isNotEmpty &&
              Store.instance
                  .subChaptersFor(_classNo, _subject, _chapter)
                  .isNotEmpty)
            section(
              'subchapter',
              Icons.account_tree_outlined,
              tr('উপ-অধ্যায়', 'Sub-chapter'),
              _subChapter.isEmpty
                  ? ''
                  : _subChapter == kSubChapterGeneral
                      ? tr('সাধারণ', 'General')
                      : subChapterLabel(_subChapter, english: isEn),
              <Widget>[
                SubChapterChips(
                  showTitle: false,
                  options: Store.instance
                      .subChaptersFor(_classNo, _subject, _chapter),
                  selected: _subChapter,
                  onSelected: (String v) =>
                      refresh(() => setState(() => _subChapter = v)),
                ),
              ],
            ),
          section(
            'source',
            Icons.source_outlined,
            tr('উৎস', 'Source'),
            _sources.length == _defaultSources().length
                ? ''
                : numStr(_sources.length),
            _sourceOptions()
                .map((String src) => checkRow(
                      sourceLabelOf(src),
                      null,
                      _sources.contains(src) &&
                          !sourceFilterDisabled(_classNo, src),
                      () {
                        if (_sources.contains(src)) {
                          _sources.remove(src);
                        } else {
                          _sources.add(src);
                        }
                      },
                      // ক্লাস ১-৮: School/College ধূসর disabled,
                      // select করা যাবে না (akter, ২০২৬-১২-২৫)।
                      disabled: sourceFilterDisabled(_classNo, src),
                    ))
                .toList(),
          ),
          if (_classNo > 8)
            section(
              'board',
              Icons.account_balance_outlined,
              tr('বোর্ড', 'Board'),
              _boardsSel.isEmpty ? '' : numStr(_boardsSel.length),
              boards
                  .map((String b) => checkRow(
                        _boardName(b),
                        boardCount[b] ?? 0,
                        _boardsSel.contains(b),
                        () {
                          if (_boardsSel.contains(b)) {
                            _boardsSel.remove(b);
                          } else {
                            _boardsSel.add(b);
                            _sources.add('board');
                            _openSections.add('year');
                          }
                        },
                      ))
                  .toList(),
            ),
          if (_classNo > 8 && years.isNotEmpty)
            section(
              'year',
              Icons.calendar_month_outlined,
              tr('সাল', 'Year'),
              _year,
              <Widget>[
                checkRow(tr('সব সাল', 'All years'), null, _year.isEmpty,
                    () => _year = ''),
                ...years.map((String y) =>
                    checkRow(y, yearCount[y], _year == y, () => _year = y)),
              ],
            ),
          section(
            'type',
            Icons.category_outlined,
            tr('টাইপ', 'Type'),
            _types.isEmpty ? '' : _types.map(typeLabel).join(' + '),
            <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  chip(tr('সব ধরন', 'All types'), _types.isEmpty,
                      () => _types.clear()),
                  ...questionTypes.keys.map((String t) => chip(
                      typeLabel(t),
                      _types.contains(t),
                      () => _types.contains(t)
                          ? _types.remove(t)
                          : _types.add(t))),
                ],
              ),
            ],
          ),
          section(
            'marks',
            Icons.star_outline,
            tr('আমার চিহ্ন', 'My marks'),
            (_reaction.isNotEmpty || _priority.isNotEmpty || _minRating > 0)
                ? '•'
                : '',
            <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  chip(
                      tr('সব', 'All'), _reaction.isEmpty, () => _reaction = ''),
                  chip(tr('✓ পেরেছি', '✓ Got it'), _reaction == 'got',
                      () => _reaction = 'got'),
                  chip(tr('✗ ভুল', '✗ Wrong'), _reaction == 'wrong',
                      () => _reaction = 'wrong'),
                  chip(tr('? সন্দেহ', '? Doubt'), _reaction == 'doubt',
                      () => _reaction = 'doubt'),
                ],
              ),
              SectionTitle(tr('গুরুত্ব (priority)', 'Priority')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  chip(
                      tr('সব', 'All'), _priority.isEmpty, () => _priority = ''),
                  chip(tr('বেশি', 'High'), _priority == 'high',
                      () => _priority = 'high'),
                  chip(tr('মাঝারি', 'Medium'), _priority == 'medium',
                      () => _priority = 'medium'),
                  chip(tr('কম', 'Low'), _priority == 'low',
                      () => _priority = 'low'),
                ],
              ),
              SectionTitle('Star rating'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  chip(tr('সব', 'All'), _minRating == 0, () => _minRating = 0),
                  for (int st = 1; st <= 5; st++)
                    chip('$st★+', _minRating == st, () => _minRating = st),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openFilter() async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr('ফিল্টার বন্ধ করো', 'Close filter'),
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (BuildContext dialogContext, Animation<double> a1,
          Animation<double> a2) {
        final double w = MediaQuery.of(dialogContext).size.width;
        return Align(
          alignment: Alignment.centerLeft,
          child: Material(
            color: Theme.of(dialogContext).scaffoldBackgroundColor,
            borderRadius:
                const BorderRadius.horizontal(right: Radius.circular(22)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: w * 0.86 > 340 ? 340 : w * 0.86,
              height: double.infinity,
              child: StatefulBuilder(
                builder: (BuildContext context, StateSetter setDrawer) {
                  return SafeArea(
                    child: Column(
                      children: <Widget>[
                        Expanded(child: _filterPanel(setDrawer)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                          child: SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kPrimary,
                                foregroundColor: kOnPrimary,
                                minimumSize: const Size(0, 50),
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                              child: Text(tr('প্রশ্ন দেখো', 'See questions')),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
      transitionBuilder: (BuildContext context, Animation<double> anim,
          Animation<double> a2, Widget child) {
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          child: child,
        );
      },
    );
    if (mounted) setState(() {});
  }

  void _addQuestion() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuestionFormScreen(
          classNo: _classNo,
          division: _division,
          subject: _subject,
          chapter: _chapter.isEmpty
              ? (Store.instance.chaptersWithRemote(_subject, _classNo).isEmpty
                  ? ''
                  : Store.instance.chaptersWithRemote(_subject, _classNo).first)
              : _chapter,
          source: _sources.isEmpty
              ? sourcesForClass(_classNo).first
              : _sources.first,
          type: _types.isEmpty ? 'mcq' : _types.first,
          board: _boardsSel.isEmpty ? '' : _boardsSel.first,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.instance.dataVersion,
      builder: (BuildContext context, int _, Widget? child) {
        // Filter বদলালেই পেজ ১ থেকে server থেকে নতুন পেজ।
        if (_filterSig != _loadedSig && !_loadingPage) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _filterSig != _loadedSig) {
              _page = 1;
              unawaited(_loadPage(1));
            }
          });
        }
        final List<Question> list = _displayQuestions;
        final List<String> subChapterOptions = _chapter.isEmpty
            ? const <String>[]
            : Store.instance.subChaptersFor(_classNo, _subject, _chapter);
        final int total = _displayTotal;
        final String subtitle = _classNo > 8
            ? '${classLabel(_classNo)} · ${divisionLabel(_division)}'
            : classLabel(_classNo);
        // ওপরের compact bar (search/count/download/উপ-অধ্যায়):
        // প্রথমে দেখা যাবে, নিচে পড়তে scroll করলে লুকিয়ে
        // প্রশ্নের জায়গা বাড়বে, ওপরে scroll করলে ফিরবে
        // (akter, ২০২৬-১২-২৪)। শুধু bar অংশটাই rebuild হয়।
        final Widget topBars = ValueListenableBuilder<bool>(
          valueListenable: _barsVisible,
          builder: (BuildContext context, bool visible, Widget? child) {
            // Instant show/hide: scroll-এর মাঝে 180ms layout
            // animation list-কে আটকে/ঝাঁকি দিত।
            return visible ? child! : const SizedBox(width: double.infinity);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: _searchCtl,
                            style: const TextStyle(fontSize: 14),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText:
                                  tr('প্রশ্ন খুঁজো…', 'Search questions…'),
                              prefixIcon:
                                  Icon(Icons.search, color: kMuted, size: 20),
                              prefixIconConstraints: const BoxConstraints(
                                  minWidth: 36, minHeight: 36),
                              suffixIcon: IconButton(
                                tooltip: 'Filter',
                                visualDensity: VisualDensity.compact,
                                icon: Badge(
                                  isLabelVisible: _activeFilterCount > 0,
                                  label: Text('$_activeFilterCount'),
                                  backgroundColor: kAmber,
                                  textColor: kPrimary,
                                  child: Icon(Icons.filter_list,
                                      color: kPrimary, size: 21),
                                ),
                                onPressed: _openFilter,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 9),
                            ),
                            onChanged: (String v) {
                              // প্রতি keystroke-এ পুরো subject scan নয়।
                              _searchTimer?.cancel();
                              _searchTimer =
                                  Timer(const Duration(milliseconds: 250), () {
                                if (mounted) {
                                  setState(() => _search = v);
                                }
                              });
                            },
                          ),
                        ),
                        if (widget.makeMode) ...<Widget>[
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kAmber,
                              foregroundColor: kPrimary,
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            onPressed: _addQuestion,
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(tr('প্রশ্ন যোগ করো', 'Add question')),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                          tr('মোট ${numStr(total)}টি প্রশ্ন · পেজ ${numStr(_page)}/${numStr(questionPageCount(total))} · একবারে ${numStr(kQuestionsPerPage)}টা',
                              'Total ${numStr(total)} questions · page $_page/${questionPageCount(total)} · $kQuestionsPerPage at a time'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: kMuted, fontSize: 11.5)),
                    ),
                  ],
                ),
              ),
              _chapterDownloadBar(),
              if (subChapterOptions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SubChapterChips(
                      showTitle: false,
                      compact: true,
                      options: subChapterOptions,
                      selected: _subChapter,
                      onSelected: (String v) => setState(() => _subChapter = v),
                    ),
                  ),
                ),
              if (_pageError.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(_pageError,
                            style: TextStyle(color: kMuted, fontSize: 12)),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () =>
                            unawaited(_loadPage(_page, force: true)),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(tr('আবার চেষ্টা করো', 'Try again')),
                      ),
                    ],
                  ),
                ),
              if (_loadingPage)
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: LinearProgressIndicator(minHeight: 3),
                ),
              if (widget.makeMode && list.isNotEmpty)
                ValueListenableBuilder<int>(
                  valueListenable: Store.instance.selectionVersion,
                  builder: (BuildContext context, int _, Widget? child) =>
                      Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
                    child: Row(
                      children: <Widget>[
                        Checkbox(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          // selected সংখ্যা তালিকার চেয়ে কম হলে পুরো
                          // তালিকা scan না করেই false (instant)।
                          value: Store.instance
                                      .selectedCountFor(_classNo, _subject) >=
                                  list.length &&
                              list.every((Question q) =>
                                  Store.instance.selectedIds.contains(q.id)),
                          activeColor: kPrimary,
                          onChanged: (bool? v) {
                            if (v == true) {
                              Store.instance.selectAll(
                                  list.map((Question q) => q.id),
                                  classNo: _classNo,
                                  subject: _subject);
                            } else {
                              Store.instance
                                  .deselectAll(list.map((Question q) => q.id));
                            }
                          },
                        ),
                        Expanded(
                            child: Text(
                                tr('এই পেজের সব সিলেক্ট করো',
                                    'Select all on this page'),
                                style: const TextStyle(fontSize: 13))),
                        Icon(Icons.checklist, color: kMuted, size: 18),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
        final Widget mainColumn = Column(
          children: <Widget>[
            topBars,
            Expanded(
              child: list.isEmpty && _loadingPage
                  ? const Center(child: CircularProgressIndicator())
                  : list.isEmpty
                      ? emptyQuestionsView(context,
                          classNo: _classNo,
                          division: _division,
                          subject: _subject,
                          onRetry: _pageError.isEmpty
                              ? null
                              : () => unawaited(_loadPage(1, force: true)),
                          downloadedMessage: _pageError.isNotEmpty
                              ? _pageError
                              : tr('এই filter-এ কোনো প্রশ্ন নেই।\n',
                                      'No questions match this filter.\n') +
                                  (widget.makeMode
                                      ? tr(
                                          'Filter বদলে দেখো, অথবা “প্রশ্ন যোগ করো” দিয়ে নিজের প্রশ্ন যোগ করো।',
                                          'Change the filter, or add your own question with “Add question”.')
                                      : tr('Filter বদলে দেখো।',
                                          'Try changing the filter.')))
                      : RefreshIndicator(
                          onRefresh: () => _loadPage(_page, force: true),
                          child: Builder(builder: (BuildContext context) {
                            // উদ্দীপক group: উদ্দীপক একবার, সব
                            // linked MCQ একসঙ্গে (akter,
                            // ২০২৬-১২-২৫) — পেজের ভেতরে ভাঙবে না।
                            final List<Object> items = groupStimulusItems(list);
                            final List<int> starts = <int>[];
                            int running = (_page - 1) * kQuestionsPerPage + 1;
                            for (final Object item in items) {
                              starts.add(running);
                              running += item is StimulusMcqGroup
                                  ? item.questions.length
                                  : 1;
                            }
                            final bool showGrammar = _chapter.isNotEmpty &&
                                _subject.toLowerCase().contains('english');
                            // English 2nd-এর ওপরে Grammar Note PDF
                            // (class-wise সব নিয়ম+example এক PDF)।
                            final bool showGrammarNote =
                                isEnglishSecondPaperName(_classNo, _subject) ||
                                    isAdmissionEnglish(_classNo, _subject);
                            // Practice-এ instruction ওপরে একবারই
                            // bold; প্রশ্ন বানানোতে প্রতি প্রশ্নের
                            // সঙ্গেই থাকে (akter, 2026-12-26)।
                            final String headerInstruction =
                                !widget.makeMode && _chapter.isNotEmpty
                                    ? practiceInstructionFor(_chapter, list)
                                    : '';
                            final bool showRearrange =
                                headerInstruction.isNotEmpty;
                            return ListView.builder(
                              controller: _listScroll,
                              cacheExtent: 600,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 16),
                              // Grammar নিয়ম list-এর ভেতরে item 0:
                              // আগে non-scrollable top bar-এ থাকায়
                              // নিয়ম খোলা থাকলে প্রশ্ন list-এর
                              // জায়গাই থাকত না, scroll আটকে যেত
                              // (SSC Preposition, akter ২০২৬-১২-২৫)।
                              itemCount: items.length +
                                  (showGrammar ? 1 : 0) +
                                  (showGrammarNote ? 1 : 0) +
                                  (showRearrange ? 1 : 0),
                              itemBuilder: (BuildContext context, int rawI) {
                                if (showRearrange && rawI == 0) {
                                  return instructionHeaderCard(
                                      headerInstruction,
                                      marks: englishPatternSlotFor(
                                                  classNo: _classNo,
                                                  subject: _subject,
                                                  chapter: _chapter,
                                                  stem: list.first.stem)
                                              ?.marksText ??
                                          '');
                                }
                                if (showGrammarNote &&
                                    rawI == (showRearrange ? 1 : 0)) {
                                  return GrammarNotePdfButton(
                                    key: ValueKey<String>(
                                        'grammarnote|$_classNo|$_subject'),
                                    classNo: _classNo,
                                    subject: _subject,
                                  );
                                }
                                if (showGrammar &&
                                    rawI ==
                                        (showGrammarNote ? 1 : 0) +
                                            (showRearrange ? 1 : 0)) {
                                  return GrammarRulesCard(
                                    key: ValueKey<String>(
                                        'grammar|$_classNo|$_subject|$_chapter'),
                                    classNo: _classNo,
                                    subject: _subject,
                                    chapter: _chapter,
                                  );
                                }
                                final int i = rawI -
                                    (showGrammar ? 1 : 0) -
                                    (showGrammarNote ? 1 : 0) -
                                    (showRearrange ? 1 : 0);
                                final Object item = items[i];
                                if (item is StimulusMcqGroup) {
                                  final List<int> numbers = <int>[
                                    for (int k = 0;
                                        k < item.questions.length;
                                        k++)
                                      starts[i] + k,
                                  ];
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      stimulusHeaderCard(
                                          numbers, item.stimulus),
                                      for (int k = 0;
                                          k < item.questions.length;
                                          k++)
                                        RepaintBoundary(
                                          key: ValueKey<String>(
                                              item.questions[k].id),
                                          child: QuestionCard(
                                            question: item.questions[k]
                                                .copyWith(
                                                    stem:
                                                        item.questionTexts[k]),
                                            number: numbers[k],
                                            selectable: widget.makeMode,
                                            hideInstruction: showRearrange,
                                            selectionClassNo: _classNo,
                                            selectionSubject: _subject,
                                            groupIds: <String>[
                                              for (final Question gq
                                                  in item.questions)
                                                gq.id,
                                            ],
                                          ),
                                        ),
                                    ],
                                  );
                                }
                                final Question q = item as Question;
                                return RepaintBoundary(
                                  key: ValueKey<String>(q.id),
                                  child: QuestionCard(
                                    question: q,
                                    number: starts[i],
                                    selectable: widget.makeMode,
                                    hideInstruction: showRearrange,
                                    selectionClassNo: _classNo,
                                    selectionSubject: _subject,
                                  ),
                                );
                              },
                            );
                          }),
                        ),
            ),
            if ((_loadingPage || _revealing) && list.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            _paginationBar(),
            // Sticky সিলেক্ট বার — শুধু প্রশ্ন বানানোর মোডে।
            // Select বদলালে শুধু এই বারটাই rebuild হয়।
            if (widget.makeMode)
              ValueListenableBuilder<int>(
                valueListenable: Store.instance.selectionVersion,
                builder: (BuildContext context, int _, Widget? child) {
                  final int selectedCount =
                      Store.instance.selectedCountFor(_classNo, _subject);
                  return Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: kPrimary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            tr('${numStr(selectedCount)}টি সিলেক্ট করা',
                                '${numStr(selectedCount)} selected'),
                            style: TextStyle(
                                color: kOnPrimary, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (selectedCount > 0)
                          IconButton(
                            tooltip: tr('সিলেকশন মুছো', 'Clear selection'),
                            icon:
                                Icon(Icons.delete_outline, color: Colors.white),
                            onPressed: () => Store.instance.clearSelected(
                                classNo: _classNo, subject: _subject),
                          ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kAmber,
                            foregroundColor: kPrimary,
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: selectedCount == 0
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => SortScreen(
                                          classNo: _classNo,
                                          subject: _subject,
                                          targetSetId: widget.targetSetId),
                                    ),
                                  );
                                },
                          child: Text(widget.targetSetId == null
                              ? tr('সেট তৈরি করুন →', 'Create set →')
                              : tr('এই সেটে যোগ করো →', 'Add to this set →')),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        );
        return Scaffold(
          // Keyboard উঠলে তালিকা resize/rebuild হবে না (search ওপরে)।
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            leading: exameliaBackButton(context),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(subjectLabel(_subject),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(subtitle, style: TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
            actions: <Widget>[
              // পরিচালনা শুধু প্রশ্ন বানানোতে (edit যেখানে হয়)।
              if (widget.makeMode) managementButton(context),
              // Author edit mode toggle (pencil): tap = প্রতি প্রশ্নে
              // pencil দেখাও/লুকাও।
              if (widget.makeMode) authorEditToggleButton(context),
              themeModeTopButton(),
              fontSizeTopButton(),
              IconButton(
                tooltip: 'Filter',
                icon: Badge(
                  isLabelVisible: _activeFilterCount > 0,
                  label: Text('$_activeFilterCount'),
                  backgroundColor: kAmber,
                  textColor: kPrimary,
                  child: Icon(Icons.tune),
                ),
                onPressed: _openFilter,
              ),
              IconButton(
                tooltip: tr('প্র্যাকটিস', 'Practice'),
                icon: Icon(Icons.play_circle_outline),
                onPressed: list.isEmpty
                    ? null
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PracticeScreen(
                              title: tr('$_subject · প্র্যাকটিস',
                                  '${subjectLabel(_subject)} · Practice'),
                              questions: list,
                            ),
                          ),
                        );
                      },
              ),
            ],
          ),
          // Filter কখনো প্রশ্নের page ঢাকবে না: ওপরের filter
          // icon-এ tap করলেই panel আসবে, বাছা শেষে বন্ধ।
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: mainColumn,
            ),
          ),
        );
      },
    );
  }
}

/// প্রশ্নের format (printed paper-এর মতো): number line-এ শুধু
/// number বামে, board name + year একদম ডানদিকে; প্রশ্নের লেখা
/// পরের line থেকে পুরো width জুড়ে। CQ marks bracket থাকে না।
/// প্রশ্নের পাশের উৎস-লেবেল: বোর্ড প্রশ্নে "ঢাকা বোর্ড · 2025",
/// Admission (classNo 13)-এ board ঘরে বিশ্ববিদ্যালয়ের নাম থাকে,
/// তাই "বোর্ড" যোগ না করে শুধু বিশ্ববিদ্যালয় + সাল।
String questionSourceTag(Question q) {
  // akter 2026-12-27: শুধু Board label; Model/School/sourceLabel নয়।
  if (q.classNo == 13) {
    return q.board.isEmpty
        ? ''
        : (q.year.isEmpty ? q.board : '${q.board} · ${q.year}');
  }
  // Board+year থাকলে board label-ই (bv): source extra/
  // school হলেও board প্রশ্ন Extra হয়ে যাবে না; board
  // না থাকলেই Extra।
  if (q.board.trim().isNotEmpty) {
    final String name = boardTitle(q.board);
    return q.year.isEmpty ? name : '$name ${q.year}';
  }
  if (q.source == 'extra' || q.source == 'school' || q.source == 'college') {
    return 'Extra';
  }
  return '';
}

/// বৃত্ত-ভরাট ধাঁচের অপশন চিহ্ন (তালিকা/Practice/Self Test):
/// গোল বৃত্তের ভেতরে ক/খ/গ/ঘ বা A/B/C/D, "ক." স্টাইল নয়।
Widget optionCircleLetter(String letter, {bool filled = false}) {
  // English Roman option: i. ii. iii. iv. — circle/bracket নয়।
  if (isRomanOptionLetter(letter)) {
    return SizedBox(
      width: 30,
      height: 24,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text('${letter.toLowerCase()}.',
            style: TextStyle(
                fontSize: 13.5,
                height: 1,
                fontWeight: FontWeight.w700,
                color: filled ? kPrimary : kInk)),
      ),
    );
  }
  return Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? kPrimary : Colors.transparent,
      border: Border.all(color: filled ? kPrimary : kMuted, width: 1.4),
    ),
    child: Text(letter,
        style: TextStyle(
            fontSize: 12.5,
            height: 1,
            fontWeight: FontWeight.w700,
            color: filled ? kOnPrimary : kInk)),
  );
}

/// MCQ option কয় কলামে সাজবে (akter, 2026-12-26): ছোট option
/// পাশাপাশি ২টা, কিন্তু লম্বা option অর্ধেক বক্সে চাপা পড়বে না —
/// অর্ধেক প্রস্থে ২ লাইনের বেশি হলে পুরো প্রস্থে একটা একটা করে
/// নিচে নিচে যাবে, লেখা ১–২ লাইনে শেষ হবে। হিসাব আসল
/// available width দিয়ে (mini/split window-এও ঠিক থাকে),
/// MediaQuery screen width দিয়ে নয়।
int mcqOptionColumns(List<String> options, double availableWidth,
    {double fontSize = 14.5}) {
  if (options.length < 2 || availableWidth < 300) return 1;
  final double halfTextW = (availableWidth - 8) / 2 - 52;
  if (halfTextW < 70) return 1;
  // গড় অক্ষর-প্রস্থ fontSize-এর প্রায় অর্ধেক; markup/math চিহ্ন বাদ।
  final double charsPerLine = halfTextW / (fontSize * 0.52);
  for (final String raw in options) {
    final String text = raw
        .replaceAll(RegExp(r'[*_$\\{}]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.length > charsPerLine) return 1;
    // একটানা লম্বা শব্দও অর্ধেক বক্সে ভাঙবে — পুরো প্রস্থে যাক।
    for (final String word in text.split(' ')) {
      if (word.length > charsPerLine) return 1;
    }
  }
  return 2;
}

double mcqOptionWidth(List<String> options, double availableWidth,
    {double fontSize = 14.5, double spacing = 8}) {
  return mcqOptionColumns(options, availableWidth, fontSize: fontSize) == 1
      ? availableWidth
      : (availableWidth - spacing) / 2;
}

/// Edit form-এ Bold/Italic/Underline বাটন — select করা লেখায়
/// চিহ্ন বসে, প্রশ্নপত্রে/তালিকায় সেই অংশটাই বদলায়।
Widget markupToolbar(TextEditingController controller) {
  Widget btn(String label, String marker, String placeholder, TextStyle style) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10)),
      onPressed: () => wrapSelectionWithMarkup(controller, marker, placeholder),
      child: Text(label, style: style),
    );
  }

  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(children: <Widget>[
      btn('B', '**', tr('লেখা', 'text'),
          const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(width: 8),
      btn('I', '*', tr('লেখা', 'text'),
          const TextStyle(fontStyle: FontStyle.italic)),
      const SizedBox(width: 8),
      btn('U', '__', tr('লেখা', 'text'),
          const TextStyle(decoration: TextDecoration.underline)),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
            tr('লেখা select করে B/I/U চাপো', 'Select text, then tap B/I/U'),
            style: TextStyle(fontSize: 12, color: kMuted)),
      ),
    ]),
  );
}

Widget questionStemBlock(int number, Question q, TextStyle style,
    {bool showSourceTag = true,
    bool hideRearrangeInstruction = false,
    bool hideInstruction = false}) {
  // Matching-এর marks/board prefix এখানেও বাদ (root
  // normalize, 2026-12-27-aw) — board+year ডানদিকে একবার।
  final String stem = normalizeEnglishStem(q.stem,
      subject: q.subject, chapter: q.chapter, classNo: q.classNo);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${numStr(number)}.',
            style: style.copyWith(fontWeight: FontWeight.w800),
          ),
          Expanded(
            child: showSourceTag && questionSourceTag(q).isNotEmpty
                ? Text(
                    questionSourceTag(q),
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 12, color: kMuted),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      const SizedBox(height: 4),
      SizedBox(
        width: double.infinity,
        child: MathText(
            (hideInstruction || hideRearrangeInstruction)
                ? (splitQuestionInstruction(stripEmbeddedBoardTag(
                            stripCqMarks(stem), q.classNo))
                        ?.body ??
                    stripRearrangeInstruction(
                        stripEmbeddedBoardTag(stripCqMarks(stem), q.classNo)))
                : stripEmbeddedBoardTag(stripCqMarks(stem), q.classNo),
            style: style),
      ),
    ],
  );
}

/// Rearrange section-এর ওপরে instruction একবারই
/// (akter, 2026-12-26) — প্রতি item-এ আবার নয়।
Widget rearrangeInstructionCard() => instructionHeaderCard(
    'Rearrange the following sentences in a coherent order.');

/// Practice-এ instruction section-এর ওপরে একবারই bold
/// (akter, 2026-12-26) — প্রতি প্রশ্নে আবার নয়। প্রশ্ন
/// বানানো/paper-এ প্রতি প্রশ্নের সঙ্গেই instruction থাকে।
/// Marks heading-এর একদম ডানদিকে একবারই (Q6 Matching
/// 5, akter 2026-12-27-aw) — প্রতি card-এ নয়।
Widget instructionHeaderCard(String instruction, {String marks = ''}) {
  return Card(
    color: kSoft,
    margin: const EdgeInsets.only(bottom: 10),
    child: Padding(
      padding: const EdgeInsets.all(13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              instruction,
              style: TextStyle(
                  fontSize: 15.5, fontWeight: FontWeight.w800, color: kPrimary),
            ),
          ),
          if (marks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                marks,
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: kPrimary),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Practice list-এর header instruction: প্রথম প্রশ্নের stem
/// থেকে তোলা, না পেলে chapter-এর canonical।
String practiceInstructionFor(String chapter, List<Question> list) {
  // Root slot instruction (2026-12-27-br): Practice header,
  // প্রশ্ন বানানো, Sample, paper একই board instruction।
  if (list.isNotEmpty) {
    final EnglishPatternSlot? slot = englishPatternSlotFor(
        classNo: list.first.classNo,
        subject: list.first.subject,
        chapter: chapter,
        stem: list.first.stem);
    if (slot != null && slot.instruction.trim().isNotEmpty) {
      return slot.instruction;
    }
  }
  // Cloze with Clues (Q1, 2026-12-27-bc): Practice header,
  // প্রশ্ন বানানো আর paper-এ একই canonical instruction —
  // board ভেদে stem-এর variant নয়।
  final String chLow = chapter.toLowerCase();
  if (chLow.contains('cloze') && !chLow.contains('without')) {
    return canonicalChapterInstruction(chapter);
  }
  // Right Form (Q3, 2026-12-27-be): Practice header,
  // প্রশ্ন বানানো আর paper-এ একই canonical instruction —
  // board ভেদে stem-এর variant নয়, marks 5 একবার ডানে।
  if (chLow.contains('right form') || chLow.contains('correct form of verb')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('changing sentence') || chLow.contains('transformation')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('tag question')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('suffix') || chLow.contains('prefix')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('preposition')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('connector')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('punctuation')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('paragraph')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('formal letter') || chLow.contains('application')) {
    return canonicalChapterInstruction(chapter);
  }
  if (chLow.contains('composition')) {
    return canonicalChapterInstruction(chapter);
  }
  // HSC table sections (2026-12-27-bp): Practice header-এ
  // canonical instruction + marks একবার ডানে; Flow Chart-এর
  // topic প্রতি card-এর stem-এই থাকে (split হয় না)।
  if (chLow.contains('special phrase') ||
      chLow.contains('synonym') ||
      chLow.contains('antonym') ||
      chLow.contains('flow chart') ||
      RegExp(r'\bgraph\b|\bchart\b').hasMatch(chLow)) {
    return canonicalChapterInstruction(chapter);
  }
  for (final Question q in list) {
    final QuestionInstruction? split = splitQuestionInstruction(
        normalizeEnglishStem(q.stem,
            subject: q.subject, chapter: q.chapter, classNo: q.classNo));
    if (split != null) return split.instruction;
  }
  return canonicalChapterInstruction(chapter);
}

/// উদ্দীপক group-এর header: heading-এ আসল প্রশ্ন নম্বর,
/// তার নিচে উদ্দীপক একবারই (akter, ২০২৬-১২-২৫)।
Widget stimulusHeaderCard(List<int> numbers, String stimulus) {
  return Card(
    color: kSoft,
    child: Padding(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(stimulusHeading(numbers, english: isEn),
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: kPrimary)),
          const SizedBox(height: 6),
          MathText(stimulus,
              style: TextStyle(fontSize: 15.5, color: kInk, height: 1.5)),
        ],
      ),
    ),
  );
}

class QuestionCard extends StatefulWidget {
  const QuestionCard({
    super.key,
    required this.question,
    required this.number,
    this.selectable = false,
    this.showAnswer = true,
    this.selectionClassNo,
    this.selectionSubject,
    this.groupIds = const <String>[],
    this.hideInstruction = false,
  });
  final Question question;
  final int number;
  final bool selectable;

  /// কোন class+subject draft-এ সিলেক্ট যাবে (screen-এর scope)।
  /// না দিলে প্রশ্নের নিজের class+subject।
  final int? selectionClassNo;
  final String? selectionSubject;

  /// উদ্দীপক group-এর সদস্য হলে সব সদস্যের id — একটায় tap
  /// করলে পুরো group একসঙ্গে select/deselect হয়, group
  /// কখনো ভাঙে না।
  final List<String> groupIds;

  /// Practice-এ instruction ওপরে একবারই — কার্ডে আবার নয়।
  /// প্রশ্ন বানানোতে false: প্রতি প্রশ্নের সঙ্গেই instruction।
  final bool hideInstruction;

  /// উত্তর/ব্যাখ্যা শুধু Practice-এ। প্রশ্ন বানানো/Auto/সেট দেখায়
  /// false — ব্যাখ্যা Practice-only (standing rule)।
  final bool showAnswer;
  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  int? _picked;
  bool _authorDeleted = false;
  @override
  Widget build(BuildContext context) {
    if (_authorDeleted) return const SizedBox.shrink();
    final Question q = widget.question;
    final bool selectable = widget.selectable;
    final int number = widget.number;
    final List<String> letters = optionLettersForSubject(q.subject);
    // এক build-এ একবারই হিসাব (আগে option-প্রতি আবার হতো)।
    final String sourceTag = questionSourceTag(q);
    final int? correctIndex = correctOptionIndex(q);
    void toggleSelect() {
      if (widget.groupIds.length > 1) {
        final bool all = widget.groupIds
            .every((String id) => Store.instance.selectedIds.contains(id));
        if (all) {
          Store.instance.deselectAll(widget.groupIds);
        } else {
          Store.instance.selectAll(widget.groupIds,
              classNo: widget.selectionClassNo ?? q.classNo,
              subject: widget.selectionSubject ?? q.subject);
        }
      } else {
        Store.instance.toggleSelected(q.id,
            classNo: widget.selectionClassNo ?? q.classNo,
            subject: widget.selectionSubject ?? q.subject);
      }
    }

    return Card(
      // প্রশ্নে প্রশ্নে ফাঁক (akter, 2026-12-26): কার্ডের নিচে
      // বেশি জায়গা, যাতে এক প্রশ্ন আরেকটার গায়ে না লাগে।
      margin: const EdgeInsets.only(bottom: 18),
      // প্রশ্ন বানানো (selectable) mode-এ পুরো কার্ডে tap = select/deselect।
      // Practice mode-এ selectable false, তাই আগের মতোই।
      child: InkWell(
        onTap: selectable ? toggleSelect : null,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (selectable)
                    // শুধু এই বক্সটাই select-এ বদলায়; কার্ড/তালিকা নয়।
                    // শুধু এই প্রশ্নের বক্স: অন্য প্রশ্ন select করলে
                    // এই কার্ড rebuild হয় না (instant select)।
                    ValueListenableBuilder<bool>(
                      valueListenable: Store.instance.selectionNotifier(q.id),
                      builder:
                          (BuildContext context, bool selected, Widget? child) {
                        return InkWell(
                          onTap: toggleSelect,
                          child: Container(
                            width: 24,
                            height: 24,
                            margin: const EdgeInsets.only(right: 10, top: 1),
                            decoration: BoxDecoration(
                              color: selected ? kAmber : kSurface,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: selected ? kAmber : kBorder,
                                width: 2,
                              ),
                            ),
                            child: selected
                                ? Icon(Icons.check, size: 16, color: kPrimary)
                                : null,
                          ),
                        );
                      },
                    ),
                  Text(
                    // Sub-number root (2026-12-27-bs): Practice/
                    // প্রশ্ন বানানো card-এও (a)(b)(c), সরাসরি
                    // নম্বর নয় — slot count অনুযায়ী cycle।
                    () {
                      final EnglishPatternSlot? slot = englishPatternSlotFor(
                          classNo: q.classNo,
                          subject: q.subject,
                          chapter: q.chapter,
                          stem: q.stem);
                      if (slot != null && slot.count > 1) {
                        return slot.subLabel((number - 1) % slot.count);
                      }
                      return '${numStr(number)}.';
                    }(),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: kInk,
                      height: 1.45,
                    ),
                  ),
                  // Board+year একদম ডানে (2026-12-27-aw):
                  // Spacer+Flexible-এ tag মাঝখানে বসত
                  // (flex ভাগাভাগি) — Expanded-এর ভেতরে
                  // end-aligned Row-তে সত্যিই ডানদিকে।
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        // আসল marks ডানদিকে (akter, build 173: সব
                        // short-এ 2 দেখাত) — English pattern slot
                        // থেকে, নাহলে ধরন অনুযায়ী।
                        Builder(builder: (BuildContext context) {
                          final EnglishPatternSlot? slot =
                              englishPatternSlotFor(
                                  classNo: q.classNo,
                                  subject: q.subject,
                                  chapter: q.chapter,
                                  stem: q.stem);
                          final String marks = hideHeaderMarksForChapter(
                                  q.chapter,
                                  subject: q.subject)
                              ? ''
                              : slot?.perItemMarksText ??
                                  (q.type == 'cq'
                                      ? '10'
                                      : q.type == 'short' ||
                                              q.type == 'textbook'
                                          ? '2'
                                          : q.type == 'mcq'
                                              ? '1'
                                              : '');
                          if (marks.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(marks,
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: kPrimary)),
                          );
                        }),
                        if (sourceTag.isNotEmpty)
                          Flexible(
                            child: Text(
                              sourceTag,
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 12, color: kMuted),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Pencil শুধু author edit mode চালু থাকলে দেখায়
                  // (top bar-এর pencil icon দিয়ে toggle)।
                  // পরিচালনা edit mode: edit pencil-এর পাশেই
                  // delete (akter, ২০২৬-১২-২৪)। শুধু author-ই
                  // দেখবে; সাধারণ user-এর কাছে কিছুই আসবে না।
                  if (AuthController.instance.isAuthor)
                    ValueListenableBuilder<bool>(
                      valueListenable: authorEditMode,
                      builder: (BuildContext context, bool on, Widget? child) =>
                          on
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    IconButton(
                                      tooltip: tr('পরিচালনা: edit করো',
                                          'Management: edit'),
                                      icon: Icon(Icons.edit_outlined,
                                          color: kPrimary),
                                      onPressed: () =>
                                          Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              AuthorQuestionFormScreen(
                                            existing: q,
                                            published: true,
                                            confirmPublish: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: tr('পরিচালনা: delete করো',
                                          'Management: delete'),
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.red),
                                      onPressed: () async {
                                        final bool? ok = await showDialog<bool>(
                                          context: context,
                                          builder: (BuildContext c) =>
                                              AlertDialog(
                                            title: Text(tr(
                                                'প্রশ্নটা delete করবে?',
                                                'Delete this question?')),
                                            content: Text(tr(
                                                'Server থেকেই মুছে যাবে — সব user-এর তালিকা থেকে সরবে। ফেরত আনা যাবে না।',
                                                'It will be removed on the server for everyone. This cannot be undone.')),
                                            actions: <Widget>[
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.of(c).pop(false),
                                                child: Text(tr('না', 'No')),
                                              ),
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.of(c).pop(true),
                                                child: Text(tr(
                                                    'হ্যাঁ, delete করো',
                                                    'Yes, delete')),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (ok != true) return;
                                        try {
                                          await AuthController.instance
                                              .authorDeleteQuestion(q.id);
                                          if (mounted) {
                                            setState(
                                                () => _authorDeleted = true);
                                          }
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(SnackBar(
                                                    content: Text(tr(
                                                        'প্রশ্ন delete হয়েছে ✓',
                                                        'Question deleted ✓'))));
                                          }
                                        } catch (_) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(SnackBar(
                                                    content: Text(tr(
                                                        'Delete হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
                                                        'Delete failed — check internet and retry'))));
                                          }
                                        }
                                      },
                                    ),
                                  ],
                                )
                              : const SizedBox.shrink(),
                    ),
                  if (selectable && Store.instance.isLocalQuestion(q.id))
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, color: kMuted),
                      onSelected: (String v) async {
                        if (v == 'edit') {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => QuestionFormScreen(existing: q),
                            ),
                          );
                        } else if (v == 'delete') {
                          final bool? ok = await showDialog<bool>(
                            context: context,
                            builder: (BuildContext c) => AlertDialog(
                              title: Text(
                                  tr('প্রশ্ন মুছবে?', 'Delete this question?')),
                              content: Text(
                                tr('এই প্রশ্নটা মুছে যাবে। সেভ করা সেট থেকেও বাদ যাবে।',
                                    'This question will be deleted and removed from saved sets.'),
                              ),
                              actions: <Widget>[
                                TextButton(
                                  onPressed: () => Navigator.of(c).pop(false),
                                  child: Text(tr('না', 'No')),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(c).pop(true),
                                  child: Text(tr('হ্যাঁ, মুছো', 'Yes, delete')),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await Store.instance.deleteQuestion(q.id);
                          }
                        }
                      },
                      itemBuilder: (BuildContext context) =>
                          <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'edit',
                          child: Text(tr('Edit করো', 'Edit')),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text(tr('মুছে ফেলো', 'Delete')),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: MathText(
                  widget.hideInstruction
                      ? (splitQuestionInstruction(stripEmbeddedBoardTag(
                                  stripCqMarks(normalizeEnglishStem(q.stem,
                                      subject: q.subject, chapter: q.chapter)),
                                  q.classNo))
                              ?.body ??
                          stripRearrangeInstruction(stripEmbeddedBoardTag(
                              stripCqMarks(normalizeEnglishStem(q.stem,
                                  subject: q.subject, chapter: q.chapter)),
                              q.classNo)))
                      : stripEmbeddedBoardTag(
                          stripCqMarks(normalizeEnglishStem(q.stem,
                              subject: q.subject, chapter: q.chapter)),
                          q.classNo),
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    color: kInk,
                    // বহু লাইনের প্রশ্নে line spacing একটু বেশি —
                    // আগে চাপা লাগত (akter)।
                    height: 1.62,
                  ),
                ),
              ),
              if (q.options.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List<Widget>.generate(q.options.length, (int i) {
                      final String letter =
                          i < letters.length ? letters[i] : numStr(i + 1);
                      final int? correct = correctIndex;
                      final bool answered = _picked != null;
                      final bool isCorrectOpt = answered && correct == i;
                      final bool isWrongPick =
                          _picked == i && correct != null && correct != i;
                      final bool pickedUnknown =
                          _picked == i && correct == null;
                      final bool dark =
                          Theme.of(context).brightness == Brightness.dark;
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: selectable
                            ? () => Store.instance.toggleSelected(q.id,
                                classNo: widget.selectionClassNo ?? q.classNo,
                                subject: widget.selectionSubject ?? q.subject)
                            : () {
                                setState(() => _picked = i);
                                // Practice করলেই progress বাড়বে (আলাদা mark নয়)।
                                final int? c = correctIndex;
                                if (c != null) {
                                  Store.instance.setReactionValue(
                                      q.id, i == c ? 'got' : 'wrong');
                                }
                              },
                        child: Container(
                          width: mcqOptionWidth(q.options, box.maxWidth),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isCorrectOpt
                                ? (dark ? kGoodBg : kGoodBg)
                                : isWrongPick
                                    ? (dark ? kBadBg : kBadBg)
                                    : pickedUnknown
                                        ? kAmberSoft
                                        : kSoft,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isCorrectOpt
                                  ? kGood
                                  : isWrongPick
                                      ? kBad
                                      : pickedUnknown
                                          ? kAmber
                                          : kBorder,
                              width:
                                  isCorrectOpt || isWrongPick || pickedUnknown
                                      ? 2
                                      : 1,
                            ),
                          ),
                          child: Row(children: <Widget>[
                            optionCircleLetter(letter, filled: _picked == i),
                            const SizedBox(width: 8),
                            Expanded(
                              child: MathText(
                                q.options[i],
                                style: TextStyle(
                                  fontSize: 14.5,
                                  color: kInk,
                                  fontWeight: _picked == i
                                      ? FontWeight.w800
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            if (isCorrectOpt)
                              Icon(Icons.check_circle, size: 18, color: kGood),
                            if (isWrongPick)
                              Icon(Icons.cancel, size: 18, color: kBad),
                          ]),
                        ),
                      );
                    }),
                  ),
                ),
              ],
              if (!selectable && _picked != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  correctIndex == null
                      ? tr(
                          'এই প্রশ্নের উত্তর জানা নেই — তোমার বাছাইটা রাখা হলো।',
                          'Answer not known for this question — your pick is kept.')
                      : _picked == correctIndex
                          ? tr('✓ সঠিক উত্তর! উত্তর: ', '✓ Correct! Answer: ') +
                              q.options[correctIndex]
                          : tr('✗ ভুল হয়েছে। সঠিক উত্তর: ',
                                  '✗ Wrong. Correct answer: ') +
                              q.options[correctIndex],
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: correctIndex == null
                        ? kMuted
                        : _picked == correctIndex
                            ? kGood
                            : kBad,
                  ),
                ),
                if (q.explanation.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? kSoft
                          : kSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kPrimary),
                    ),
                    child: MathText(
                        '${tr('ব্যাখ্যা', 'Explanation')}: ${q.explanation}',
                        style: TextStyle(color: kInk, height: 1.6)),
                  ),
                ],
              ],
              if (!selectable &&
                  widget.showAnswer &&
                  (q.answer.isNotEmpty || q.type == 'cq' || q.type == 'short'))
                AnswerToggle(
                    answer: q.answer, explanation: q.explanation, question: q),
              QuestionMarks(question: q),
            ],
          ),
        ),
      ),
    );
  }
}

/// প্রতি প্রশ্নে reaction / priority / star — daricomma ধাঁচে, ফোনেই সেভ থাকে।
class QuestionMarks extends StatelessWidget {
  const QuestionMarks({super.key, required this.question});
  final Question question;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.instance.marksVersion,
      builder: (BuildContext context, int _, Widget? child) {
        final Store store = Store.instance;
        final String reaction = store.reactions[question.id] ?? '';
        final String priority = store.priorities[question.id] ?? '';
        final int rating = store.ratings[question.id] ?? 0;
        Widget react(String value, IconData icon, String tip, Color color) {
          final bool on = reaction == value;
          return IconButton(
            tooltip: tip,
            visualDensity: VisualDensity.compact,
            icon: Icon(icon, size: 20, color: on ? color : kMuted),
            onPressed: () => store.setReaction(question.id, value),
          );
        }

        return Row(
          children: <Widget>[
            react('got', Icons.check_circle, tr('পেরেছি', 'Got it'), kGood),
            react('wrong', Icons.cancel, tr('ভুল হয়েছে', 'Wrong'), kBad),
            react('doubt', Icons.help, tr('সন্দেহ আছে', 'Doubt'),
                modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8))),
            PopupMenuButton<String>(
              tooltip: tr('গুরুত্ব (priority)', 'Priority'),
              icon: Icon(Icons.flag,
                  size: 20,
                  color: priority == 'high'
                      ? kBad
                      : priority == 'medium'
                          ? kAmber
                          : priority == 'low'
                              ? kSky
                              : kMuted),
              onSelected: (String v) => store.setPriority(question.id, v),
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                    value: 'high',
                    child: Text(tr('🔴 বেশি গুরুত্ব', '🔴 High priority'))),
                PopupMenuItem<String>(
                    value: 'medium',
                    child: Text(tr('🟡 মাঝারি গুরুত্ব', '🟡 Medium priority'))),
                PopupMenuItem<String>(
                    value: 'low',
                    child: Text(tr('🔵 কম গুরুত্ব', '🔵 Low priority'))),
                PopupMenuItem<String>(
                    value: '', child: Text(tr('গুরুত্ব নেই', 'No priority'))),
              ],
            ),
            PopupMenuButton<int>(
              tooltip: 'Star rating',
              icon: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(rating > 0 ? Icons.star : Icons.star_border,
                      size: 20, color: rating > 0 ? kAmber : kMuted),
                  if (rating > 0)
                    Text('$rating',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: kAmber)),
                ],
              ),
              onSelected: (int v) => store.setRating(question.id, v),
              itemBuilder: (BuildContext context) => <PopupMenuEntry<int>>[
                for (int s = 5; s >= 1; s--)
                  PopupMenuItem<int>(value: s, child: Text('${'★' * s} $s')),
                PopupMenuItem<int>(
                    value: 0, child: Text(tr('Rating নেই', 'No rating'))),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// নিজের প্রশ্ন যোগ / edit করার ফর্ম। উত্তর যোগ করা হয় না।
class QuestionFormScreen extends StatefulWidget {
  const QuestionFormScreen({
    super.key,
    this.existing,
    this.classNo = 9,
    this.division = '',
    this.subject = '',
    this.chapter = '',
    this.source = 'general',
    this.type = 'mcq',
    this.board = '',
  });
  final Question? existing;
  final int classNo;
  final String division;
  final String subject;
  final String chapter;
  final String source;
  final String type;
  final String board;

  @override
  State<QuestionFormScreen> createState() => _QuestionFormScreenState();
}

class _QuestionFormScreenState extends State<QuestionFormScreen> {
  late int _classNo;
  late String _division;
  late String _subject;
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  late String _chapter;
  late String _source;
  late String _type;
  late String _board;
  final TextEditingController _stem = TextEditingController();
  final TextEditingController _year = TextEditingController();
  final TextEditingController _institution = TextEditingController();
  final List<TextEditingController> _options =
      List<TextEditingController>.generate(4, (_) => TextEditingController());

  @override
  void initState() {
    super.initState();
    final Question? e = widget.existing;
    _classNo = e?.classNo ?? widget.classNo;
    _division = e?.division ?? widget.division;
    if (_classNo > 8 && _division.isEmpty) _division = divisions.first;
    _subject = e?.subject ?? widget.subject;
    _englishVersion = subjectInVersion(_subject, englishVersion: true) &&
        !subjectInVersion(_subject, englishVersion: false);
    final List<String> subs = subjectsForVersion(
        Store.instance.subjectsWithRemote(_classNo, _division),
        englishVersion: _englishVersion);
    if (subs.isNotEmpty && !subs.contains(_subject)) {
      _subject = subs.first;
    }
    final List<String> chapters =
        Store.instance.chaptersWithRemote(_subject, _classNo);
    _chapter = e?.chapter ?? widget.chapter;
    if (chapters.isNotEmpty && !chapters.contains(_chapter)) {
      _chapter = chapters.first;
    }
    _source = e?.source ?? widget.source;
    if (!sourcesForClass(_classNo).contains(_source)) {
      _source = sourcesForClass(_classNo).first;
    }
    _type = e?.type ?? widget.type;
    _board = e?.board ?? widget.board;
    if (!boards.contains(_board)) _board = boards.first;
    _stem.text = e?.stem ?? '';
    _year.text = e?.year ?? '';
    _institution.text = e?.institution ?? '';
    if (e != null) {
      for (int i = 0; i < 4 && i < e.options.length; i++) {
        _options[i].text = e.options[i];
      }
    }
  }

  @override
  void dispose() {
    _stem.dispose();
    _year.dispose();
    _institution.dispose();
    for (final TextEditingController c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  bool _savingForm = false;

  Future<void> _save() async {
    if (_savingForm) return;
    final String stem = _stem.text.trim();
    if (stem.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('প্রশ্নটা লেখো', 'Write the question'))));
      return;
    }
    List<String> options = <String>[];
    if (_type == 'mcq') {
      options =
          _options.map((TextEditingController c) => c.text.trim()).toList();
      if (options.any((String o) => o.isEmpty)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(
            content:
                Text(tr('MCQ-এর ৪টি অপশনই লেখো', 'Write all 4 MCQ options'))));
        return;
      }
    }
    final Question q = Question(
      id: widget.existing?.id ?? Store.instance.newId(),
      classNo: _classNo,
      division: _classNo > 8 ? _division : '',
      subject: _subject,
      chapter: _chapter,
      source: _source,
      type: _type,
      stem: stem,
      options: options,
      board: _source == 'board' ? _board : '',
      year: _source == 'board' ? _year.text.trim() : '',
      institution: (_source == 'school' || _source == 'college')
          ? _institution.text.trim()
          : '',
      // Edit-এ উত্তর/ব্যাখ্যা/sourceLabel/উপ-অধ্যায় হারাবে না।
      answer: widget.existing?.answer ?? '',
      explanation: widget.existing?.explanation ?? '',
      sourceLabel: widget.existing?.sourceLabel ?? '',
      subChapter: widget.existing?.subChapter ?? '',
    );
    _savingForm = true;
    try {
      if (widget.existing == null) {
        await Store.instance.addQuestion(q);
      } else {
        await Store.instance.updateQuestion(q);
      }
    } finally {
      _savingForm = false;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> subs = subjectsForVersion(
        Store.instance.subjectsWithRemote(_classNo, _division),
        englishVersion: _englishVersion);
    final List<String> chapters =
        Store.instance.chaptersWithRemote(_subject, _classNo);
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(
            widget.existing == null
                ? tr('নতুন প্রশ্ন যোগ করো', 'Add a new question')
                : tr('প্রশ্ন edit করো', 'Edit question'),
          ),
          actions: <Widget>[fontSizeTopButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          SectionTitle(tr('ক্লাস', 'Class')),
          DropdownButtonFormField<int>(
            isExpanded: true,
            key: ValueKey<int>(_classNo),
            initialValue: _classNo,
            items: classOptions
                .map((int c) => DropdownMenuItem<int>(
                      value: c,
                      child: Text(classLabel(c)),
                    ))
                .toList(),
            onChanged: (int? v) {
              if (v == null) return;
              setState(() {
                _classNo = v;
                if (_classNo <= 8) _division = '';
                if (_classNo > 8 && _division.isEmpty) {
                  _division = divisions.first;
                }
                final List<String> s = subjectsForVersion(
                    Store.instance.subjectsWithRemote(_classNo, _division),
                    englishVersion: _englishVersion);
                if (s.isNotEmpty && !s.contains(_subject)) _subject = s.first;
                if (!sourcesForClass(_classNo).contains(_source)) {
                  _source = sourcesForClass(_classNo).first;
                }
              });
            },
          ),
          if (_classNo > 8) ...<Widget>[
            SectionTitle(tr('বিভাগ', 'Division')),
            Wrap(
              spacing: 6,
              children: divisions.map((String d) {
                final bool on = _division == d;
                return ChoiceChip(
                  label: Text(divisionLabel(d)),
                  selected: on,
                  selectedColor: kPrimary,
                  labelStyle: TextStyle(color: on ? kOnPrimary : kPrimary),
                  backgroundColor: kSurface,
                  side: BorderSide(color: kBorder),
                  onSelected: (_) => setState(() {
                    _division = d;
                    final List<String> s = subjectsForVersion(
                        Store.instance.subjectsWithRemote(_classNo, _division),
                        englishVersion: _englishVersion);
                    if (s.isNotEmpty && !s.contains(_subject))
                      _subject = s.first;
                  }),
                );
              }).toList(),
            ),
          ],
          SectionTitle(tr('বিষয়', 'Subject')),
          VersionMenu(
            englishVersion: _englishVersion,
            onChanged: (bool v) => setState(() {
              _englishVersion = v;
              _subject =
                  versionCounterpart(_subject, englishVersion: v) ?? _subject;
            }),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey<String>('subject-$_subject'),
            initialValue: subs.contains(_subject)
                ? _subject
                : (subs.isEmpty ? null : subs.first),
            items: subs
                .map(
                  (String s) =>
                      DropdownMenuItem<String>(value: s, child: Text(s)),
                )
                .toList(),
            onChanged: (String? v) {
              if (v == null) return;
              setState(() => _subject = v);
            },
          ),
          SectionTitle(tr('অধ্যায়', 'Chapter')),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey<String>('chapter-$_chapter'),
            initialValue: chapters.contains(_chapter)
                ? _chapter
                : (chapters.isEmpty ? null : chapters.first),
            items: chapters
                .map(
                  (String s) =>
                      DropdownMenuItem<String>(value: s, child: Text(s)),
                )
                .toList(),
            onChanged: (String? v) {
              if (v == null) return;
              setState(() => _chapter = v);
            },
          ),
          if (_classNo > 8) ...<Widget>[
            SectionTitle(tr('প্রশ্নের উৎস', 'Question source')),
            Wrap(
              spacing: 6,
              children: sourcesForClass(_classNo).map((String s) {
                final bool on = _source == s;
                return ChoiceChip(
                  label: Text(sourceLabelOf(s)),
                  selected: on,
                  selectedColor: kPrimary,
                  labelStyle: TextStyle(color: on ? kOnPrimary : kPrimary),
                  backgroundColor: kSurface,
                  side: BorderSide(color: kBorder),
                  onSelected: (_) => setState(() => _source = s),
                );
              }).toList(),
            ),
          ],
          if (_source == 'board') ...<Widget>[
            SectionTitle(tr('বোর্ডের নাম', 'Board name')),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: ValueKey<String>('board-$_board'),
              initialValue: _board,
              items: boards
                  .map(
                    (String b) => DropdownMenuItem<String>(
                      value: b,
                      child: Text(boardTitle(b)),
                    ),
                  )
                  .toList(),
              onChanged: (String? v) {
                if (v == null) return;
                setState(() => _board = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: tr('সাল (চাইলে)', 'Year (optional)'),
                hintText: tr('যেমন: ২০২৪', 'e.g. 2024'),
              ),
            ),
          ],
          if (_source == 'school' || _source == 'college') ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              controller: _institution,
              decoration: InputDecoration(
                labelText: _source == 'school'
                    ? tr('স্কুলের নাম (চাইলে)', 'School name (optional)')
                    : tr('কলেজের নাম (চাইলে)', 'College name (optional)'),
              ),
            ),
          ],
          SectionTitle(tr('প্রশ্নের ধরন', 'Question type')),
          Wrap(
            spacing: 6,
            children: questionTypes.entries.map((MapEntry<String, String> e) {
              final bool on = _type == e.key;
              return ChoiceChip(
                label: Text(typeLabel(e.key)),
                selected: on,
                selectedColor: kPrimary,
                labelStyle: TextStyle(color: on ? kOnPrimary : kPrimary),
                backgroundColor: kSurface,
                side: BorderSide(color: kBorder),
                onSelected: (_) => setState(() => _type = e.key),
              );
            }).toList(),
          ),
          SectionTitle(tr('প্রশ্ন', 'Question')),
          markupToolbar(_stem),
          TextField(
            controller: _stem,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: tr('প্রশ্নটা এখানে লেখো', 'Write the question here'),
              helperText: tr(
                  'চিত্র লাগলে শেষে লেখো: [figure:triangle] / [figure:right-triangle] / [figure:circle] / ছবির link',
                  'For a figure add at the end: [figure:triangle] / [figure:right-triangle] / [figure:circle] / image link'),
              helperMaxLines: 2,
            ),
          ),
          if (_type == 'mcq') ...<Widget>[
            SectionTitle(tr('অপশন (উত্তর দিতে হবে না)',
                'Options (no need to give the answer)')),
            for (int i = 0; i < 4; i++) ...<Widget>[
              TextField(
                controller: _options[i],
                decoration: InputDecoration(
                  labelText:
                      '${tr('অপশন', 'Option')} ${optionLettersForSubject(_subject)[i]}',
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 8),
          ElevatedButton(
              onPressed: _save,
              child: Text(tr('প্রশ্ন সেভ করো', 'Save question'))),
        ],
      ),
    );
  }
}

/// আগের সেভ করা সেট বাছাই (সেটে যোগ / সেট মার্জের জন্য,
/// akter ২০২৬-১২-২৪)। সেট না থাকলে plain বার্তা, null।
Future<QuestionSet?> pickSavedSet(
  BuildContext context, {
  required String title,
  String? excludeId,
}) async {
  final List<QuestionSet> sets =
      Store.instance.sets.where((QuestionSet e) => e.id != excludeId).toList();
  if (sets.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('আগে একটা সেট সেভ করো, তারপর তাতে যোগ করা যাবে',
            'Save a set first, then you can add to it'))));
    return null;
  }
  return showModalBottomSheet<QuestionSet>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext c) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(title,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: kPrimary)),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: sets.length,
                itemBuilder: (BuildContext c, int i) {
                  final QuestionSet set = sets[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: kAmberSoft,
                      child: Icon(Icons.folder_open, color: kPrimary),
                    ),
                    title: Text(set.name,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(tr(
                        '${numStr(set.questionIds.length)}টি প্রশ্ন আছে',
                        '${set.questionIds.length} questions')),
                    onTap: () => Navigator.of(c).pop(set),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

/// সিলেক্ট করা প্রশ্ন সাজানো + নাম দিয়ে সেট সেভ করা।
class SortScreen extends StatefulWidget {
  const SortScreen({super.key, this.classNo, this.subject, this.targetSetId});

  /// কোন class+subject draft সাজানো হবে। না দিলে সবশেষে
  /// ছোঁয়া draft — অন্য ক্লাসের প্রশ্ন এখানে মিশবে না।
  final int? classNo;
  final String? subject;

  /// সেভ করা সেটের ভেতর থেকে এলে সরাসরি ওই সেটেই যোগ হবে,
  /// আবার সেট বাছতে হবে না।
  final String? targetSetId;
  @override
  State<SortScreen> createState() => _SortScreenState();
}

class _SortScreenState extends State<SortScreen> {
  late List<Question> _list;
  int? _scopeClass;
  String? _scopeSubject;
  final TextEditingController _name = TextEditingController();

  /// নাম লিখলেই পুরো screen (তালিকাসহ) rebuild নয় — শুধু
  /// নিচের বাটনগুলো চালু/বন্ধ হয়।
  final ValueNotifier<bool> _hasName = ValueNotifier<bool>(false);
  String _preset = '';
  final Map<String, int> _marks = <String, int>{
    'mcq': 1,
    'cq': 10,
    'short': 2,
    'textbook': 2,
  };

  int get _totalMarks => paperTotalMarks(_list, _marks).round();

  /// English pattern section অনুযায়ী marks (slot একবারই
  /// গোনা, sub-item যতই থাকুক) — chips-এর যোগফল
  /// পূর্ণমানের সমান থাকবে (2026-12-27-br)।
  Map<String, double> _englishSectionMarks() {
    final Map<String, double> out = <String, double>{};
    final Set<String> seenSlots = <String>{};
    final Map<String, int> seenCount = <String, int>{};
    for (final Question q in _list) {
      if (q.type == 'passage') continue;
      final EnglishPatternSlot? slot = englishPatternSlotFor(
          classNo: q.classNo,
          subject: q.subject,
          chapter: q.chapter,
          stem: q.stem);
      if (slot == null) continue;
      final int seen = seenCount[slot.countKey] ?? 0;
      seenCount[slot.countKey] = seen + 1;
      if (seen >= slot.effectiveAnswerCount) continue;
      out[slot.section] = (out[slot.section] ?? 0) + slot.perItemMarks;
      seenSlots.add(slot.countKey);
    }
    return out;
  }

  String get _title => _name.text.trim().isEmpty
      ? tr('প্রশ্নপত্র', 'Question paper')
      : _name.text.trim();

  Future<void> _applyPreset(String key) async {
    // key: class/monthly/half/yearly/model
    final Map<String, (String, String, String, String)> presets =
        <String, (String, String, String, String)>{
      'class': (
        tr('ক্লাস টেস্ট', 'Class Test'),
        tr('সময়: ৩০ মিনিট', 'Time: 30 minutes'),
        tr('পূর্ণমান: ২০', 'Full marks: 20'),
        tr('নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
            'Instructions: Answer all questions.')
      ),
      'monthly': (
        tr('মাসিক পরীক্ষা', 'Monthly Exam'),
        tr('সময়: ১ ঘণ্টা', 'Time: 1 hour'),
        tr('পূর্ণমান: ৫০', 'Full marks: 50'),
        tr('নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
            'Instructions: Answer all questions.')
      ),
      'half': (
        tr('অর্ধবার্ষিক পরীক্ষা', 'Half-Yearly Exam'),
        tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours'),
        tr('পূর্ণমান: ১০০', 'Full marks: 100'),
        tr('নির্দেশনা: ক বিভাগের সব MCQ ও খ বিভাগের যেকোনো প্রশ্নের উত্তর দাও।',
            'Instructions: Answer all MCQs and any creative questions as directed.')
      ),
      'yearly': (
        tr('বার্ষিক পরীক্ষা', 'Annual Exam'),
        tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours'),
        tr('পূর্ণমান: ১০০', 'Full marks: 100'),
        tr('নির্দেশনা: ক বিভাগের সব MCQ ও খ বিভাগের যেকোনো প্রশ্নের উত্তর দাও।',
            'Instructions: Answer all MCQs and any creative questions as directed.')
      ),
      'model': (
        tr('মডেল টেস্ট', 'Model Test'),
        tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours'),
        tr('পূর্ণমান: ১০০', 'Full marks: 100'),
        tr('নির্দেশনা: বোর্ড পরীক্ষার মতো করে সব প্রশ্নের উত্তর দাও।',
            'Instructions: Answer like the board exam.')
      ),
    };
    final (String exam, String time, String marks, String ins) = presets[key]!;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('examelia_header_exam', exam);
    await prefs.setString('examelia_header_time', time);
    await prefs.setString(
        'examelia_header_marks',
        _list.isEmpty
            ? marks
            : '${tr('পূর্ণমান', 'Full marks')}: ${numStr(_totalMarks)}');
    await prefs.setString('examelia_header_instructions', ins);
    await prefs.setBool('examelia_header_show_instructions', true);
    if (_list.isNotEmpty) {
      final Question q = _list.first;
      await prefs.setString(
          'examelia_header_subject', '${tr('বিষয়', 'Subject')}: ${q.subject}');
      await prefs.setString('examelia_header_classLine',
          '${tr('শ্রেণি', 'Class')}: ${classLabel(q.classNo)}');
    }
    if (mounted) {
      setState(() => _preset = key);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(tr('$exam format বসে গেছে ✓', '$exam format applied ✓'))));
    }
  }

  List<Question> _pool({String type = '', Question? like}) {
    // তালিকা খালি থাকলে পুরো bank থেকে যেকোনো class/subject নয়।
    if (_list.isEmpty) return <Question>[];
    final Set<String> have = _list.map((Question q) => q.id).toSet();
    final Iterable<Question> base = Store.instance
        .questionsForSubject(_list.first.classNo, _list.first.subject);
    return base.where((Question q) {
      if (have.contains(q.id)) return false;
      if (!classVisibleIn(q.classNo, _list.first.classNo) ||
          !questionMatchesSubject(
              q, _list.first.classNo, _list.first.subject)) {
        return false;
      }
      if (type.isNotEmpty && q.type != type) return false;
      // Swap: একই অধ্যায়/source/board-এর প্রশ্নই বদলি হবে।
      if (like != null) {
        if (like.chapter.isNotEmpty && q.chapter != like.chapter) {
          return false;
        }
        if (q.source != like.source) return false;
        if (like.board.isNotEmpty && q.board != like.board) return false;
      }
      return true;
    }).toList();
  }

  void _syncOrder() =>
      Store.instance.setSelectedOrder(_list.map((Question q) => q.id).toList(),
          classNo: _scopeClass, subject: _scopeSubject);

  void _addQuestions(List<Question> qs) {
    // একই প্রশ্ন (একই লেখা, আলাদা id) দুইবার ঢুকবে না।
    final Set<String> stems =
        _list.map((Question q) => q.stem.trim().toLowerCase()).toSet();
    final List<Question> fresh = qs
        .where((Question q) => stems.add(q.stem.trim().toLowerCase()))
        .toList();
    if (fresh.length < qs.length && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('একই প্রশ্ন দুইবার ছিল — একবারই রাখা হলো',
              'Duplicate questions were kept only once'))));
    }
    setState(() => _list.addAll(fresh));
    Store.instance.selectAll(fresh.map((Question q) => q.id),
        classNo: _scopeClass, subject: _scopeSubject);
    _syncOrder();
  }

  Future<void> _autoAdd() async {
    int count = 5;
    final Map<String, int> wanted = <String, int>{};
    Set<String> sources = <String>{''};
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setD) => AlertDialog(
          title: Text(tr('+Auto প্রশ্ন', '+Auto questions')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_list.isNotEmpty &&
                  isStandardEnglishAuto(
                      _list.first.classNo, _list.first.subject))
                Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  Text(
                      tr('প্রতিটি slot-এ কয়টা নিবা বাছো — ০ দিলে বাদ',
                          'Choose how many of each slot — 0 excludes'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: SingleChildScrollView(
                      child: Column(children: <Widget>[
                        for (final StandardEnglishSlot slot
                            in standardEnglishSlots(
                                _list.first.classNo, _list.first.subject))
                          Row(children: <Widget>[
                            Expanded(
                                child: Text('${slot.q} · ${slot.label}',
                                    style: TextStyle(
                                        color: (wanted[standardSlotKey(slot)] ??
                                                    slot.count) ==
                                                0
                                            ? kMuted
                                            : kInk,
                                        decoration:
                                            (wanted[standardSlotKey(slot)] ??
                                                        slot.count) ==
                                                    0
                                                ? TextDecoration.lineThrough
                                                : null))),
                            NumericStepper(
                              value:
                                  wanted[standardSlotKey(slot)] ?? slot.count,
                              min: 0,
                              max: slot.wholeTable ? 1 : 20,
                              fontSize: 13,
                              onChanged: (int v) =>
                                  setD(() => wanted[standardSlotKey(slot)] = v),
                            ),
                          ]),
                      ]),
                    ),
                  ),
                ])
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () =>
                            setD(() => count = count > 1 ? count - 1 : 1)),
                    Text(numStr(count),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w900)),
                    IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () =>
                            setD(() => count = count < 50 ? count + 1 : 50)),
                  ],
                ),
              const SizedBox(height: 8),
              Text(tr('কোন source থেকে যোগ করবা', 'Which source to add from'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final (String value, String bn, String en)
                      in autoSourceOptionsFor(
                          _list.isEmpty ? 9 : _list.first.classNo,
                          subject: _list.isEmpty ? '' : _list.first.subject))
                    ChoiceChip(
                      label: Text(tr(bn, en)),
                      selected: sources.contains(value) &&
                          !autoSourceChipDisabled(
                              _list.isEmpty ? 9 : _list.first.classNo, value),
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: autoSourceChipDisabled(
                                  _list.isEmpty ? 9 : _list.first.classNo,
                                  value)
                              ? kMuted.withValues(alpha: 0.55)
                              : sources.contains(value)
                                  ? kOnPrimary
                                  : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: autoSourceChipDisabled(
                              _list.isEmpty ? 9 : _list.first.classNo, value)
                          ? null
                          : (_) => setD(
                              () => sources = toggleAutoSource(sources, value)),
                    ),
                ],
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
                onPressed: () => Navigator.of(c).pop(false),
                child: Text(tr('না', 'No'))),
            ElevatedButton(
                onPressed: () => Navigator.of(c).pop(true),
                child: Text(tr('যোগ করো', 'Add'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await Future<void>.delayed(Duration.zero);
    // English standard subject-এ +Auto random নয়: ঘাটতি
    // slot পূরণ করে board order (2026-12-28-bx)।
    if (_list.isNotEmpty &&
        isStandardEnglishAuto(_list.first.classNo, _list.first.subject)) {
      final result = standardAutoPick(
        pool: _pool(),
        classNo: _list.first.classNo,
        subject: _list.first.subject,
        existing: _list,
        wantedCounts: wanted,
        accept: (Question q) => autoSourcesMatch(sources, q.source),
      );
      if (result.picked.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(tr(
                  result.missing.isEmpty
                      ? 'Standard paper ইতিমধ্যে পূর্ণ'
                      : 'এই slot-গুলোতে প্রশ্ন নেই: ${result.missing.join(', ')}',
                  result.missing.isEmpty
                      ? 'Standard paper already complete'
                      : 'No questions for: ${result.missing.join(', ')}'))));
        }
        return;
      }
      _addQuestions(result.picked);
      setState(() => _list = sortEnglishBoardOrder(
          _list, _list.first.classNo, _list.first.subject));
      _syncOrder();
      if (result.missing.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'এই slot-গুলোতে প্রশ্ন নেই: ${result.missing.join(', ')}',
                'No questions for: ${result.missing.join(', ')}'))));
      }
      return;
    }
    // পুরো pool shuffle নয়: reservoir-এ শুধু দরকারি কয়টা।
    final Random rnd = Random();
    final List<Question> pool = <Question>[];
    int seenCount = 0;
    for (final Question q in _pool()) {
      if (!autoSourcesMatch(sources, q.source)) continue;
      seenCount++;
      if (pool.length < count) {
        pool.add(q);
      } else {
        final int j = rnd.nextInt(seenCount);
        if (j < count) pool[j] = q;
      }
      if (seenCount % 700 == 0) {
        await Future<void>.delayed(Duration.zero);
        if (!mounted) return;
      }
    }
    if (pool.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                tr('যোগ করার মতো আর প্রশ্ন নেই', 'No more questions to add'))));
      }
      return;
    }
    _addQuestions(pool);
  }

  Future<void> _moreAdd() async {
    final List<Question> pool = _pool();
    final Set<String> picked = <String>{};
    String query = '';
    Timer? searchTimer;
    String matchedQuery = '\u0000';
    List<Question> matchedCache = pool;
    final bool? ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext c) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setD) {
          // খোঁজার ফল cache: checkbox tap-এ sheet rebuild
          // হলেও পুরো pool আবার scan নয়; query বদলালেই হিসাব।
          if (query != matchedQuery) {
            matchedQuery = query;
            final String q = query.toLowerCase();
            matchedCache = q.isEmpty
                ? pool
                : pool
                    .where((Question e) => containsFolded(e.stem, q))
                    .toList();
          }
          final List<Question> matched = matchedCache;
          final List<Question> shown = matched.take(80).toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(c).size.height * 0.85,
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      decoration: InputDecoration(
                        labelText:
                            tr('+আরো প্রশ্ন খুঁজো', 'Search more questions'),
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (String v) {
                        // প্রতি অক্ষরে পুরো pool scan নয়।
                        searchTimer?.cancel();
                        searchTimer =
                            Timer(const Duration(milliseconds: 250), () {
                          setD(() => query = v.trim());
                        });
                      },
                    ),
                  ),
                  if (matched.length > shown.length)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                          tr('আরো ${numStr(matched.length - shown.length)}টি আছে — খুঁজে ছোট করো',
                              '${matched.length - shown.length} more — search to narrow'),
                          style: TextStyle(color: kMuted, fontSize: 12)),
                    ),
                  Expanded(
                    child: shown.isEmpty
                        ? Center(
                            child: Text(
                                tr('যোগ করার মতো প্রশ্ন নেই',
                                    'No questions to add'),
                                style: TextStyle(color: kMuted)))
                        : ListView.builder(
                            itemCount: shown.length,
                            itemBuilder: (BuildContext c, int i) {
                              final Question q = shown[i];
                              return CheckboxListTile(
                                value: picked.contains(q.id),
                                title: MathText(stripCqMarks(q.stem),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                subtitle: Text(<String>[
                                  typeLabel(q.type),
                                  if (questionSourceTag(q).isNotEmpty)
                                    questionSourceTag(q),
                                  if (q.chapter.isNotEmpty) q.chapter,
                                ].join(' · ')),
                                onChanged: (bool? v) => setD(() {
                                  if (v == true) {
                                    picked.add(q.id);
                                  } else {
                                    picked.remove(q.id);
                                  }
                                }),
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: ElevatedButton(
                      onPressed: picked.isEmpty
                          ? null
                          : () => Navigator.of(c).pop(true),
                      child: Text(tr('${numStr(picked.length)}টি যোগ করো',
                          'Add ${picked.length}')),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok == true) {
      _addQuestions(pool.where((Question q) => picked.contains(q.id)).toList());
    }
  }

  void _swap(int i) {
    // পুরো pool shuffle নয়: এক pass-এ এলোমেলো একটা।
    final Random rnd = Random();
    Question? pick;
    int seenCount = 0;
    for (final Question q in _pool(type: _list[i].type, like: _list[i])) {
      seenCount++;
      if (rnd.nextInt(seenCount) == 0) pick = q;
    }
    final List<Question> pool = pick == null ? <Question>[] : <Question>[pick];
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('বদলির মতো একই ধরনের প্রশ্ন নেই',
              'No same-type question to swap'))));
      return;
    }
    final String oldId = _list[i].id;
    setState(() => _list[i] = pool.first);
    Store.instance.deselect(oldId);
    Store.instance.selectAll(<String>[pool.first.id],
        classNo: _scopeClass, subject: _scopeSubject);
    _syncOrder();
  }

  Question _shuffledCopy(Question q, Random rnd,
      [Map<String, List<int>>? record]) {
    final int? correct = correctOptionIndex(q);
    if (q.options.length < 2 || correct == null) return q;
    final List<int> order = List<int>.generate(q.options.length, (int i) => i)
      ..shuffle(rnd);
    record?[q.id] = List<int>.of(order);
    final List<String> opts = order.map((int i) => q.options[i]).toList();
    final int newCorrect = order.indexOf(correct);
    const List<String> letters = <String>['ক', 'খ', 'গ', 'ঘ', 'ঙ'];
    return q.copyWith(options: opts, answer: letters[newCorrect]);
  }

  bool _makingSets = false;

  Future<void> _makeSets() async {
    if (_makingSets) return;
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('আগে সেটের নাম লেখো', 'Write a set name first'))));
      return;
    }
    if (_list.isEmpty) return;
    int count = 2;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setD) => AlertDialog(
          title: Text(tr('Set ক/খ/গ/ঘ বানাও', 'Make Set A/B/C/D')),
          content: Wrap(
            spacing: 8,
            children: <Widget>[
              for (int n = 2; n <= 4; n++)
                ChoiceChip(
                  label: Text(tr('${numStr(n)}টা সেট', '$n sets')),
                  selected: count == n,
                  onSelected: (_) => setD(() => count = n),
                ),
            ],
          ),
          actions: <Widget>[
            TextButton(
                onPressed: () => Navigator.of(c).pop(false),
                child: Text(tr('না', 'No'))),
            ElevatedButton(
                onPressed: () => Navigator.of(c).pop(true),
                child: Text(tr('বানাও', 'Make'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    _makingSets = true;
    final List<String> labels = isEn
        ? const <String>['A', 'B', 'C', 'D']
        : const <String>['ক', 'খ', 'গ', 'ঘ'];
    final List<(String, List<Question>)> made = <(String, List<Question>)>[];
    for (int i = 0; i < count; i++) {
      final Random rnd =
          Random(DateTime.now().microsecondsSinceEpoch + i * 7919);
      final Map<String, List<int>> order = <String, List<int>>{};
      final List<Question> qs = _list
          .map((Question q) => _shuffledCopy(q, rnd, order))
          .toList()
        ..shuffle(rnd);
      made.add((labels[i], qs));
      final bool savedOk = await Store.instance.addSet(QuestionSet(
        id: Store.instance.newId(),
        name: '$_title · ${tr('সেট', 'Set')} ${labels[i]}',
        questionIds: qs.map((Question q) => q.id).toList(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
        optionOrder: order,
      ));
      if (!savedOk && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('একটা সেট ফোনে সেভ হয়নি — আবার চেষ্টা করো',
                'One set could not be saved — please try again'))));
      }
    }
    _makingSets = false;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(tr('সেট তৈরি ও সেভ হয়েছে ✓', 'Sets made and saved ✓'),
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: kPrimary)),
              const SizedBox(height: 10),
              for (final (String label, List<Question> qs) in made)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                        backgroundColor: kAmberSoft,
                        child: Text(label,
                            style: TextStyle(
                                color: kPrimary, fontWeight: FontWeight.w900))),
                    title: Text('$_title · ${tr('সেট', 'Set')} $label'),
                    subtitle: Text(tr(
                        '${numStr(qs.length)}টি প্রশ্ন · আলাদা উত্তরমালা',
                        '${qs.length} questions · separate answer key')),
                    trailing: Wrap(
                      spacing: 2,
                      children: <Widget>[
                        IconButton(
                          tooltip: tr('A4 দেখুন', 'View A4'),
                          icon: const Icon(Icons.description_outlined),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PaperPreviewScreen(
                                  title: '$_title · ${tr('সেট', 'Set')} $label',
                                  questions: qs),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'PDF',
                          icon: const Icon(Icons.download_outlined),
                          onPressed: () => downloadPaper(context,
                              title: '$_title · ${tr('সেট', 'Set')} $label',
                              questions: qs,
                              setLabel: '${tr('সেট', 'Set')} $label'),
                        ),
                        IconButton(
                          tooltip: tr('উত্তরমালা', 'Answer key'),
                          icon: const Icon(Icons.fact_check_outlined),
                          onPressed: () => downloadPaper(context,
                              title: '$_title · ${tr('সেট', 'Set')} $label',
                              questions: qs,
                              answerKeyOnly: true,
                              setLabel: '${tr('সেট', 'Set')} $label'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // Draft scope ঠিক করো: screen থেকে এলে ওই class+subject,
    // নাহলে সবশেষে ছোঁয়া draft। অন্য draft ছোঁয়া হয় না।
    if (widget.classNo != null && widget.subject != null) {
      _scopeClass = widget.classNo;
      _scopeSubject = widget.subject;
    } else {
      final (int, String)? parts = Store.instance
          .selectionScopeParts(Store.instance.activeSelectionScope());
      _scopeClass = parts?.$1;
      _scopeSubject = parts?.$2;
    }
    Store.instance.pruneSelected(classNo: _scopeClass, subject: _scopeSubject);
    _list = <Question>[];
    final List<String> draftIds = (_scopeClass != null && _scopeSubject != null)
        ? Store.instance.selectedIdsFor(_scopeClass!, _scopeSubject!)
        : Store.instance.selectedIds.toList();
    for (final String id in draftIds) {
      final Question? q = Store.instance.questionById(id);
      if (q != null) _list.add(q);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _hasName.dispose();
    super.dispose();
  }

  void _move(int index, int delta) {
    final int target = index + delta;
    if (target < 0 || target >= _list.length) return;
    setState(() {
      final Question q = _list.removeAt(index);
      _list.insert(target, q);
    });
    _syncOrder();
  }

  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final String name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('আগে সেটের নাম লেখো', 'Write a set name first'))));
      return;
    }
    if (_list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                tr('কোনো প্রশ্ন সিলেক্ট করা হয়নি', 'No questions selected'))),
      );
      return;
    }
    _saving = true;
    bool savedOk = false;
    try {
      savedOk = await Store.instance.addSet(
        QuestionSet(
          id: Store.instance.newId(),
          name: name,
          questionIds: _list.map((Question q) => q.id).toList(),
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } catch (_) {
      savedOk = false;
    }
    if (!savedOk) {
      _saving = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('সেট সেভ হয়নি — আবার চেষ্টা করো',
                'Set could not be saved — please try again'))));
      }
      return;
    }
    Store.instance.clearSelected(classNo: _scopeClass, subject: _scopeSubject);
    exameliaTab.value = 3;
    if (mounted) {
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
      messenger.showSnackBar(SnackBar(
          content:
              Text(tr('“$name” সেট সেভ হয়েছে ✓', '“$name” set saved ✓'))));
    }
  }

  /// সিলেক্ট করা প্রশ্ন আগের সেভ করা সেটে যোগ (নতুন সেট নয়)।
  Future<void> _addToExistingSet() async {
    if (_saving) return;
    if (_list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              tr('কোনো প্রশ্ন সিলেক্ট করা হয়নি', 'No questions selected'))));
      return;
    }
    final QuestionSet? preset = widget.targetSetId == null
        ? null
        : Store.instance.setById(widget.targetSetId!);
    final QuestionSet? target = preset ??
        await pickSavedSet(context,
            title: tr('কোন সেটে যোগ করবে?', 'Add to which set?'));
    if (target == null || !mounted) return;
    _saving = true;
    final (bool ok, int added) = await Store.instance
        .addQuestionsToSet(target.id, _list.map((Question q) => q.id));
    _saving = false;
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('সেটে যোগ সেভ হয়নি — আবার চেষ্টা করো',
              'Could not save the addition — please try again'))));
      return;
    }
    final int total = Store.instance.sets
        .firstWhere((QuestionSet e) => e.id == target.id)
        .questionIds
        .length;
    Store.instance.clearSelected(classNo: _scopeClass, subject: _scopeSubject);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (preset != null) {
      // সেটের ভেতর থেকে এসেছিল — ওই সেটেই ফিরে যাও।
      Navigator.of(context).popUntil((Route<dynamic> r) =>
          r.settings.name == 'saved-set-view' || r.isFirst);
    } else {
      exameliaTab.value = 3;
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
    }
    messenger.showSnackBar(SnackBar(
        content: Text(added == 0
            ? tr(
                '“${target.name}” সেটে এই প্রশ্নগুলো আগেই আছে — মোট ${numStr(total)}টি',
                'These questions are already in “${target.name}” — $total total')
            : tr(
                '“${target.name}” সেটে ${numStr(added)}টি যোগ হয়েছে ✓ মোট ${numStr(total)}টি',
                'Added $added to “${target.name}” ✓ $total total'))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Keyboard ওঠা-নামায় body resize হবে না, তাই তালিকা
      // বারবার তৈরি হয়ে keyboard আটকে আটকে উঠবে না।
      // নামের ঘর ওপরে, keyboard-এ ঢাকা পড়ে না।
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('সেট সাজাও', 'Arrange set')),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
            tooltip: tr('Shuffle (এলোমেলো সাজাও)', 'Shuffle'),
            icon: Icon(Icons.shuffle),
            onPressed: _list.length < 2
                ? null
                : () {
                    setState(() => _list.shuffle(Random()));
                    _syncOrder();
                  },
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: TextField(
              controller: _name,
              onChanged: (String v) => _hasName.value = v.trim().isNotEmpty,
              decoration: InputDecoration(
                labelText: tr('সেটের নাম *', 'Set name *'),
                hintText:
                    tr('যেমন: বাংলা মডেল টেস্ট ১', 'e.g. Bangla Model Test 1'),
                helperText: tr('নাম লিখলেই Preview, PDF আর Save চালু হবে',
                    'Write a name to enable Preview, PDF and Save'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                tr('মোট ${numStr(_list.length)}টি প্রশ্ন · টেনে বা ↑ ↓ দিয়ে সাজাও',
                    'Total ${numStr(_list.length)} questions · drag or use ↑ ↓ to arrange'),
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
          ),
          if (_list
                  .map((Question q) => '${q.classNo}|${q.subject}')
                  .toSet()
                  .length >
              1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(
                tr('সতর্কতা: ${numStr(_list.map((Question q) => q.subject).toSet().length)} বিষয়ের প্রশ্ন মেশানো আছে — header-এ প্রথম বিষয়টাই আসবে, +Auto/+আরো প্রথম বিষয় থেকে আসবে।',
                    'Warning: questions from ${_list.map((Question q) => q.subject).toSet().length} subjects are mixed — header and +Auto/+More use the first subject.'),
                style: TextStyle(color: kBad, fontSize: 12.5),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final (String key, String label) in <(String, String)>[
                  ('class', tr('ক্লাস টেস্ট', 'Class test')),
                  ('monthly', tr('মাসিক', 'Monthly')),
                  ('half', tr('অর্ধবার্ষিক', 'Half-yearly')),
                  ('yearly', tr('বার্ষিক', 'Annual')),
                  ('model', tr('মডেল টেস্ট', 'Model test')),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _preset == key,
                    selectedColor: kPrimary,
                    labelStyle: TextStyle(
                        color: _preset == key ? kOnPrimary : kPrimary),
                    backgroundColor: kSurface,
                    side: BorderSide(color: kBorder),
                    onSelected: (_) => _applyPreset(key),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Chip(
                  avatar: const Icon(Icons.calculate, size: 16),
                  label: Text(tr('পূর্ণমান ${numStr(_totalMarks)}',
                      'Full marks $_totalMarks')),
                ),
                // English pattern paper-এ type chips-এর হিসাব
                // (Short 12×2=24) পূর্ণমানের সঙ্গে মিলত না
                // (2026-12-27-br): section অনুযায়ী আসল marks
                // chip (Grammar 60 / Composition 40 জাতীয়)।
                if (_list.any((Question q) =>
                    englishPatternSlotFor(
                        classNo: q.classNo,
                        subject: q.subject,
                        chapter: q.chapter,
                        stem: q.stem) !=
                    null))
                  for (final MapEntry<String, double> e
                      in _englishSectionMarks().entries)
                    Chip(label: Text('${e.key} ${numStr(e.value.round())}'))
                else
                  for (final String t in <String>[
                    'mcq',
                    'cq',
                    'short',
                    'textbook'
                  ])
                    Chip(
                      label: Text(
                          '${typeLabel(t)} ${numStr(_list.where((Question q) => q.type == t).length)} × ${numStr(_marks[t]!)}'),
                    ),
                OutlinedButton.icon(
                    onPressed: _list.isEmpty ? null : _autoAdd,
                    icon: const Icon(Icons.auto_awesome, size: 17),
                    label: const Text('+Auto')),
                OutlinedButton.icon(
                    onPressed: _list.isEmpty ? null : _moreAdd,
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(tr('+আরো', '+More'))),
                OutlinedButton.icon(
                    onPressed: _list.isEmpty ? null : _makeSets,
                    icon: const Icon(Icons.copy_all, size: 17),
                    label: Text(tr('Set ক/খ/গ/ঘ', 'Sets A/B/C/D'))),
              ],
            ),
          ),
          Expanded(
            child: _list.isEmpty
                ? Center(
                    child: Text(
                      tr('কোনো প্রশ্ন সিলেক্ট করা হয়নি',
                          'No questions selected'),
                      style: TextStyle(color: kMuted),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    itemCount: _list.length,
                    onReorderItem: (int oldIndex, int newIndex) {
                      setState(() {
                        final Question q = _list.removeAt(oldIndex);
                        _list.insert(newIndex, q);
                      });
                      _syncOrder();
                    },
                    itemBuilder: (BuildContext context, int i) {
                      final Question q = _list[i];
                      return Card(
                        key: ValueKey<String>(q.id),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: kBg,
                            child: Text(
                              numStr(i + 1),
                              style: TextStyle(
                                color: kPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: MathText(
                            stripCqMarks(q.stem),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: kInk),
                          ),
                          subtitle: questionSourceTag(q).isNotEmpty
                              ? Text(questionSourceTag(q))
                              : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: tr('উপরে', 'Move up'),
                                icon: Icon(Icons.arrow_upward, size: 18),
                                onPressed: () => _move(i, -1),
                              ),
                              IconButton(
                                tooltip: tr('নিচে', 'Move down'),
                                icon: Icon(
                                  Icons.arrow_downward,
                                  size: 18,
                                ),
                                onPressed: () => _move(i, 1),
                              ),
                              IconButton(
                                tooltip: tr('বদলি', 'Swap'),
                                icon: Icon(Icons.swap_horiz, size: 18),
                                onPressed: () => _swap(i),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _hasName,
            builder: (BuildContext context, bool hasName, Widget? child) =>
                Padding(
              // Keyboard উঠলে বাটন keyboard-এর নিচে ঢাকা পড়বে না।
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              if (_list.isEmpty || !hasName) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(_list.isEmpty
                                            ? tr(
                                                'কোনো প্রশ্ন সিলেক্ট করা হয়নি',
                                                'No questions selected')
                                            : tr('আগে সেটের নাম লেখো',
                                                'Write a set name first'))));
                                return;
                              }
                              FocusScope.of(context).unfocus();
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PaperPreviewScreen(
                                    title: _name.text.trim().isEmpty
                                        ? tr('প্রশ্নপত্র', 'Question paper')
                                        : _name.text.trim(),
                                    questions: List<Question>.of(_list),
                                  ),
                                ),
                              );
                            },
                            icon: Icon(Icons.description_outlined),
                            label: Text(tr('A4 প্রশ্নপত্র দেখুন',
                                'View A4 question paper')),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              if (_list.isEmpty || !hasName) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(_list.isEmpty
                                            ? tr(
                                                'কোনো প্রশ্ন সিলেক্ট করা হয়নি',
                                                'No questions selected')
                                            : tr('আগে সেটের নাম লেখো',
                                                'Write a set name first'))));
                                return;
                              }
                              FocusScope.of(context).unfocus();
                              downloadPaper(
                                context,
                                title: _name.text.trim(),
                                questions: List<Question>.of(_list),
                              );
                            },
                            icon: Icon(Icons.download_outlined),
                            label: Text(tr('PDF Download', 'Download PDF')),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: ElevatedButton.icon(
                      // সবসময় চাপা যায়: নাম না থাকলে চাপলেই কারণ বলবে,
                      // নীরব disabled বাটন নয়।
                      onPressed: _save,
                      icon: const Icon(Icons.save),
                      label: Text(tr('সেট সেভ করো', 'Save set')),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: OutlinedButton.icon(
                      onPressed: _addToExistingSet,
                      icon: const Icon(Icons.playlist_add),
                      label: Text(widget.targetSetId == null
                          ? tr('আগের সেটে যোগ করো', 'Add to a saved set')
                          : tr('এই সেটে যোগ করো', 'Add to this set')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// সেভ করা সেট প্র্যাকটিস: প্রশ্ন ফোনে থাকলে সঙ্গে সঙ্গে
/// খোলে; memory-তে একটাও না থাকলে (local cache/server থেকে)
/// এনে তবেই খোলে — ফাঁকা প্র্যাকটিস screen নয়।
Future<void> openSavedSetPractice(BuildContext context, QuestionSet set) async {
  List<Question> questions = Store.instance.questionsOfSet(set);
  if (questions.length < set.questionIds.length) {
    await AuthController.instance.ensureQuestionsByIds(set.questionIds);
    questions = Store.instance.questionsOfSet(set);
  }
  if (!context.mounted) return;
  if (questions.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr(
            'এই সেটের প্রশ্ন এখন পাওয়া যাচ্ছে না — internet চালু করে আবার চেষ্টা করো।',
            "This set's questions are unavailable now — try again with internet on."))));
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PracticeScreen(title: set.name, questions: questions),
    ),
  );
}

class SavedTab extends StatefulWidget {
  const SavedTab({super.key});
  @override
  State<SavedTab> createState() => _SavedTabState();
}

class _SavedTabState extends State<SavedTab> {
  String _sort = 'newest'; // newest / oldest / az / za

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      // Store (সেট তালিকা) + AuthController (account-এ ওঠার
      // অবস্থা) — দুটো বদলালেই এই tab আবার আঁকা হবে।
      animation: Listenable.merge(
          <Listenable>[Store.instance, AuthController.instance]),
      builder: (BuildContext context, Widget? child) {
        final List<QuestionSet> sets =
            List<QuestionSet>.of(Store.instance.sets);
        sets.sort((QuestionSet a, QuestionSet b) {
          if (_sort == 'oldest') return a.createdAt.compareTo(b.createdAt);
          if (_sort == 'az') return a.name.compareTo(b.name);
          if (_sort == 'za') return b.name.compareTo(a.name);
          return b.createdAt.compareTo(a.createdAt);
        });
        if (sets.isEmpty && !Store.instance.setsLoaded) {
          // ফোনের storage থেকে সেট পড়া চলছে — "কোনো সেট
          // নেই" ভুল করে দেখানো যাবে না।
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(tr('সেভ করা সেট ফোন থেকে আসছে…',
                    'Loading saved sets from this phone…')),
              ],
            ),
          );
        }
        if (sets.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                tr('এখনো কোনো সেট সেভ করা হয়নি।\n', 'No sets saved yet.\n') +
                    tr('“সেট বানাও” ট্যাব থেকে প্রশ্ন সিলেক্ট করে প্রথম সেটটা বানাও।',
                        'Select questions from the “Make set” tab to create your first set.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, height: 1.5),
              ),
            ),
          );
        }
        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: <Widget>[
                  Icon(Icons.folder_special, color: kPrimary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        tr('সেভ করা সেট (${numStr(sets.length)}টি)',
                            'Saved sets (${numStr(sets.length)})'),
                        style: TextStyle(
                            fontWeight: FontWeight.w800, color: kPrimary)),
                  ),
                  DropdownButton<String>(
                    value: _sort,
                    underline: const SizedBox.shrink(),
                    items: <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                          value: 'newest',
                          child: Text(tr('নতুন আগে', 'Newest first'))),
                      DropdownMenuItem<String>(
                          value: 'oldest',
                          child: Text(tr('পুরনো আগে', 'Oldest first'))),
                      DropdownMenuItem<String>(
                          value: 'az', child: Text(tr('নাম A–Z', 'Name A–Z'))),
                      DropdownMenuItem<String>(
                          value: 'za', child: Text(tr('নাম Z–A', 'Name Z–A'))),
                    ],
                    onChanged: (String? v) =>
                        setState(() => _sort = v ?? 'newest'),
                  ),
                ],
              ),
            ),
            // Account-এ ওঠার অবস্থা ছোট করে: ফোনের copy
            // সবসময়ই আছে, এটা শুধু জানানোর জন্য।
            if (AuthController.instance.setPushPending ||
                AuthController.instance.setPushFailed ||
                AuthController.instance.lastSetPushAt != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    AuthController.instance.setPushFailed
                        ? tr(
                            'ফোনে সেভ আছে · account-এ ওঠেনি — internet পেলেই নিজে আবার চেষ্টা হবে',
                            'Saved on this phone · not in your account yet — will retry when internet is back')
                        : AuthController.instance.setPushPending
                            ? tr('ফোনে সেভ আছে · account-এ উঠছে…',
                                'Saved on this phone · uploading to your account…')
                            : tr('ফোনে ও account-এ সেভ আছে ✓',
                                'Saved on this phone and in your account ✓'),
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          AuthController.instance.setPushFailed ? kBad : kMuted,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: sets.length,
                itemBuilder: (BuildContext context, int i) {
                  final QuestionSet set = sets[i];
                  final int count = set.questionIds.length;
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: kAmberSoft,
                        child: Icon(Icons.folder_open, color: kPrimary),
                      ),
                      title: Text(
                        set.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: kPrimary,
                        ),
                      ),
                      subtitle: Text(tr(
                          '${numStr(count)}টি প্রশ্ন · ফোনেই সেভ আছে',
                          '${numStr(count)} questions · saved in your account')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: tr('সেট মার্জ করো', 'Merge sets'),
                            icon:
                                Icon(Icons.call_merge, color: kMuted, size: 20),
                            onPressed: () async {
                              final QuestionSet? other = await pickSavedSet(
                                context,
                                title: tr(
                                    '“${set.name}”-এর সঙ্গে কোন সেট মার্জ করবে?',
                                    'Merge which set into “${set.name}”?'),
                                excludeId: set.id,
                              );
                              if (other == null || !context.mounted) return;
                              final (bool ok, int added) =
                                  await Store.instance.addQuestionsToSet(
                                set.id,
                                other.questionIds,
                                optionOrder: other.optionOrder,
                              );
                              if (!context.mounted) return;
                              final int total = Store.instance.sets
                                  .firstWhere((QuestionSet e) => e.id == set.id)
                                  .questionIds
                                  .length;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text(!ok
                                        ? tr(
                                            'মার্জ সেভ হয়নি — আবার চেষ্টা করো',
                                            'Merge could not be saved — please try again')
                                        : added == 0
                                            ? tr(
                                                '“${other.name}”-এর সব প্রশ্ন আগেই “${set.name}”-এ আছে — মোট ${numStr(total)}টি',
                                                'All questions of “${other.name}” are already in “${set.name}” — $total total')
                                            : tr(
                                                '“${other.name}” মার্জ হয়েছে ✓ “${set.name}”-এ মোট ${numStr(total)}টি প্রশ্ন',
                                                '“${other.name}” merged ✓ “${set.name}” now has $total questions'))),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: tr('Duplicate (কপি বানাও)', 'Duplicate'),
                            icon: Icon(Icons.copy, color: kMuted, size: 20),
                            onPressed: () async {
                              if (_duplicateBusy) return;
                              _duplicateBusy = true;
                              try {
                                await Store.instance.duplicateSet(set);
                              } finally {
                                _duplicateBusy = false;
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(tr(
                                          '“${set.name}” এর কপি সেভ হয়েছে',
                                          'Copy of “${set.name}” saved'))),
                                );
                              }
                            },
                          ),
                          IconButton(
                            tooltip: tr('প্র্যাকটিস', 'Practice'),
                            icon: Icon(Icons.play_circle_outline,
                                color: kPrimary),
                            onPressed: count == 0
                                ? null
                                : () => openSavedSetPractice(context, set),
                          ),
                        ],
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            settings:
                                const RouteSettings(name: 'saved-set-view'),
                            builder: (_) => SetViewScreen(set: set),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class SetViewScreen extends StatefulWidget {
  const SetViewScreen({super.key, required this.set});
  final QuestionSet set;

  @override
  State<SetViewScreen> createState() => _SetViewScreenState();
}

class _SetViewScreenState extends State<SetViewScreen> {
  /// সবসময় live সেট — add/remove-এর পর পুরনো copy দেখাবে না।
  QuestionSet get set => Store.instance.setById(widget.set.id) ?? widget.set;

  /// প্রশ্ন local cache/server থেকে আনা চলছে কিনা — শেষ না
  /// হওয়া পর্যন্ত "প্রশ্ন পাওয়া যাচ্ছে না" সতর্কতা নয়,
  /// শুধু loading (আগে খুললেই ০/কম + সতর্কতা দেখাত)।
  bool _loadingQuestions = true;

  void _openAddQuestions() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
              leading: exameliaBackButton(context),
              title: Text(tr('“${set.name}”-এ প্রশ্ন যোগ করো',
                  'Add questions to “${set.name}”')),
              actions: <Widget>[fontSizeTopButton()]),
          body: ClassPicker(
            buttonText: tr('বিষয় বেছে প্রশ্ন সিলেক্ট করো →',
                'Choose a subject and select questions →'),
            onContinue: (int c, String d) => openSubjects(context, c, d,
                makeMode: true, targetSetId: set.id),
          ),
        ),
      ),
    );
  }

  Future<void> _removeQuestion(Question q) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(tr('সেট থেকে বাদ দেবে?', 'Remove from set?')),
        content: Text(tr(
            'প্রশ্নটা শুধু “${set.name}” সেট থেকে বাদ যাবে, প্রশ্ন মুছবে না।',
            'This question will only leave the “${set.name}” set; it will not be deleted.')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(tr('না', 'No')),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(tr('হ্যাঁ, বাদ দাও', 'Yes, remove')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final (bool saved, int removed) =
        await Store.instance.removeQuestionsFromSet(set.id, <String>[q.id]);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved && removed > 0
            ? tr('সেট থেকে বাদ গেছে', 'Removed from set')
            : tr('বাদ দেওয়া সেভ হয়নি — আবার চেষ্টা করো',
                'Removal could not be saved — please try again')),
        action: saved && removed > 0
            ? SnackBarAction(
                label: tr('ফিরিয়ে আনো', 'Undo'),
                onPressed: () =>
                    Store.instance.addQuestionsToSet(set.id, <String>[q.id]),
              )
            : null,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // সেটের প্রশ্ন আগে ফোনের local cache থেকে (internet
    // ছাড়াই পুরোটা), না থাকলে id ধরে server থেকে — await
    // করে শেষ হলে তবেই missing সতর্কতা। Screen সঙ্গে সঙ্গে
    // খোলে, local-এ থাকা প্রশ্ন তখনই দেখায়।
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await AuthController.instance.ensureQuestionsByIds(set.questionIds);
      if (mounted) setState(() => _loadingQuestions = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<Question> list = Store.instance.questionsOfSet(set);
        final int missing = Store.instance.missingInSet(set);
        return Scaffold(
          appBar: AppBar(
            leading: exameliaBackButton(context),
            title: Text(set.name),
            actions: <Widget>[
              fontSizeTopButton(),
              IconButton(
                tooltip: tr('প্রশ্ন যোগ করো', 'Add questions'),
                icon: Icon(Icons.playlist_add),
                onPressed: _openAddQuestions,
              ),
              // OMR সেভ করা সেটে default বন্ধ — Settings →
              // Exam Settings থেকে চালু করলেই আসবে।
              if (Store.instance.omrInSavedSet)
                IconButton(
                  tooltip: 'Generate',
                  icon: Icon(Icons.radio_button_checked),
                  onPressed: omrPaperMcqCount(list) == 0
                      ? null
                      : () => showOmrGenerate(context,
                          paperQuestions: list, title: set.name),
                ),
              IconButton(
                tooltip: tr('PDF Download', 'Download PDF'),
                icon: Icon(Icons.download_outlined),
                onPressed: list.isEmpty
                    ? null
                    : () => downloadPaper(context,
                        title: set.name, questions: list),
              ),
              IconButton(
                tooltip: tr('সেট মুছো', 'Delete set'),
                icon: Icon(Icons.delete_outline),
                onPressed: () async {
                  final bool? ok = await showDialog<bool>(
                    context: context,
                    builder: (BuildContext c) => AlertDialog(
                      title: Text(tr('সেট মুছবে?', 'Delete this set?')),
                      content: Text(tr('“${set.name}” সেটটা মুছে যাবে।',
                          'The “${set.name}” set will be deleted.')),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: Text(tr('না', 'No')),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(true),
                          child: Text(tr('হ্যাঁ, মুছো', 'Yes, delete')),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await Store.instance.deleteSet(set.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          body: Column(
            children: <Widget>[
              if (_loadingQuestions && missing > 0)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: kSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kBorder)),
                  child: Row(
                    children: <Widget>[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(tr(
                            'সেটের প্রশ্ন আসছে (${numStr(list.length)}/${numStr(set.questionIds.length)})…',
                            "Loading this set's questions (${list.length}/${set.questionIds.length})…")),
                      ),
                    ],
                  ),
                ),
              if (!_loadingQuestions && missing > 0)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: kAmberSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kAmber)),
                  child: Text(tr(
                      'সতর্কতা: এই সেটের ${numStr(set.questionIds.length)}টির মধ্যে ${numStr(missing)}টি প্রশ্ন এখন পাওয়া যাচ্ছে না — ছাপালে সেগুলো থাকবে না। ইন্টারনেট চালু করে আবার খুলো।',
                      'Warning: $missing of ${set.questionIds.length} questions in this set are unavailable — they will not print. Reopen with internet on.')),
                ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              _loadingQuestions
                                  ? tr('সেটের প্রশ্ন আসছে…',
                                      "Loading this set's questions…")
                                  : tr('এই সেটে এখন কোনো প্রশ্ন নেই',
                                      'This set has no questions now'),
                              style: TextStyle(color: kMuted),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: _openAddQuestions,
                              icon: const Icon(Icons.playlist_add),
                              label:
                                  Text(tr('প্রশ্ন যোগ করো', 'Add questions')),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: list.length,
                        itemBuilder: (BuildContext context, int i) {
                          return Stack(
                            children: <Widget>[
                              QuestionCard(
                                  question: list[i],
                                  number: i + 1,
                                  showAnswer: false),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: IconButton(
                                  tooltip:
                                      tr('সেট থেকে বাদ দাও', 'Remove from set'),
                                  icon: Icon(Icons.remove_circle_outline,
                                      color: kMuted, size: 20),
                                  onPressed: () => _removeQuestion(list[i]),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: list.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => PaperPreviewScreen(
                                      title: set.name,
                                      questions: list,
                                    ),
                                  ),
                                );
                              },
                        icon: Icon(Icons.description_outlined),
                        label: Text(tr('A4 প্রশ্নপত্র', 'A4 question paper')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: list.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AnswerKeyScreen(
                                      title: set.name,
                                      questions: list,
                                    ),
                                  ),
                                );
                              },
                        icon: Icon(Icons.fact_check_outlined),
                        label: Text(tr('উত্তরমালা', 'Answer key')),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openAddQuestions,
                        icon: const Icon(Icons.playlist_add),
                        label: Text(tr('প্রশ্ন যোগ করো', 'Add questions')),
                      ),
                    ),
                    if (Store.instance.omrInSavedSet) ...<Widget>[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: omrPaperMcqCount(list) == 0
                              ? null
                              : () => showOmrGenerate(context,
                                  paperQuestions: list, title: set.name),
                          icon: const Icon(Icons.radio_button_checked),
                          label: const Text('Generate'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: ElevatedButton(
                  onPressed: list.isEmpty
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PracticeScreen(
                                title: set.name,
                                questions: list,
                              ),
                            ),
                          );
                        },
                  child: Text(tr('এই সেট প্র্যাকটিস করো', 'Practice this set')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class PracticeTab extends StatelessWidget {
  const PracticeTab({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        final List<QuestionSet> sets = Store.instance.sets;
        return Column(
          children: <Widget>[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kAmberSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kAmber),
              ),
              child: Text(
                tr('প্র্যাকটিস মোড: ক্লাস ও বিষয় বেছে প্রশ্ন পড়ো, নিচে উত্তর দেখো। এখানে সিলেক্ট করার অপশন নেই — প্রশ্ন বানাতে “প্রশ্ন বানাও” ট্যাবে যাও।',
                    'Practice mode: choose a class and subject, read the questions and check answers below. There is no selecting here — to make questions, go to the “Make questions” tab.'),
                style: TextStyle(fontSize: 13, color: kPrimary),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                children: <Widget>[
                  for (final (String key, String label, IconData icon)
                      in <(String, String, IconData)>[
                    (
                      'wrong',
                      tr('ভুলগুলো', 'Wrong ones'),
                      Icons.cancel_outlined
                    ),
                    ('doubt', tr('সন্দেহ', 'Doubt'), Icons.help_outline),
                    ('star', '★ ' + tr('তারকা', 'Starred'), Icons.star_outline),
                  ])
                    ActionChip(
                      avatar: Icon(icon, size: 17, color: kPrimary),
                      label: Text(label),
                      onPressed: () {
                        final List<Question> qs = Store.instance.questions
                            .where((Question q) => key == 'star'
                                ? (Store.instance.ratings[q.id] ?? 0) > 0
                                : Store.instance.reactions[q.id] == key)
                            .toList();
                        if (qs.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(tr('এখানে এখনো কোনো প্রশ্ন নেই',
                                  'No questions here yet'))));
                          return;
                        }
                        Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) =>
                              PracticeScreen(title: label, questions: qs),
                        ));
                      },
                    ),
                  ActionChip(
                    avatar: Icon(Icons.history, size: 17, color: kPrimary),
                    label: Text(tr(
                        'Self Test ইতিহাস (${numStr(Store.instance.selfTestHistory.length)})',
                        'Self Test history (${Store.instance.selfTestHistory.length})')),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const SelfTestSetupScreen()),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClassPicker(
                buttonText: tr('বিষয় বেছে প্র্যাকটিস করো →',
                    'Choose a subject and practice →'),
                onContinue: (int c, String d) => openSubjects(context, c, d),
                footer: <Widget>[
                  SectionTitle(tr('সেভ করা সেট থেকে প্র্যাকটিস',
                      'Practice from saved sets')),
                  if (sets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        tr('এখনো কোনো সেট সেভ করা হয়নি।',
                            'No sets saved yet.'),
                        style: TextStyle(color: kMuted),
                      ),
                    ),
                  ...sets.map((QuestionSet set) {
                    final int count = set.questionIds.length;
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: kAmberSoft,
                          child: Icon(Icons.play_arrow, color: kPrimary),
                        ),
                        title: Text(
                          set.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: kPrimary,
                          ),
                        ),
                        subtitle: Text(tr('${numStr(count)}টি প্রশ্ন',
                            '${numStr(count)} questions')),
                        onTap: count == 0
                            ? null
                            : () => openSavedSetPractice(context, set),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// প্র্যাকটিস: অপশনে ট্যাপ করে উত্তর বেছে নেওয়া যায়।
/// উত্তর/সঠিক-ভুল/নম্বর কিছুই দেখানো হয় না (আপাতত উত্তর নেই)।
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({
    super.key,
    required this.title,
    required this.questions,
  });
  final String title;
  final List<Question> questions;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  final Map<String, int> _answers = <String, int>{};
  final Set<String> _done = <String>{};
  // সঠিক উত্তরের index একবার হিসাব (প্রতি answer/build-এ নয়)।
  late final Map<String, int?> _correct = <String, int?>{
    for (final Question q in widget.questions) q.id: correctOptionIndex(q),
  };
  // উদ্দীপক group display (akter, ২০২৬-১২-২৫)।
  late final List<Object> _displayItems = groupStimulusItems(widget.questions);
  late final Map<String, String> _stemOverride = <String, String>{
    for (final Object item in _displayItems)
      if (item is StimulusMcqGroup)
        for (int k = 0; k < item.questions.length; k++)
          item.questions[k].id: item.questionTexts[k],
  };
  late final List<(StimulusMcqGroup?, Question?, int)> _flatItems =
      _buildFlatItems();

  List<(StimulusMcqGroup?, Question?, int)> _buildFlatItems() {
    final List<(StimulusMcqGroup?, Question?, int)> out =
        <(StimulusMcqGroup?, Question?, int)>[];
    int number = 1;
    for (final Object item in _displayItems) {
      if (item is StimulusMcqGroup) {
        out.add((item, null, number));
        for (final Question q in item.questions) {
          out.add((null, q, number));
          number++;
        }
      } else {
        out.add((null, item as Question, number));
        number++;
      }
    }
    return out;
  }

  String get _feedbackSummary {
    int right = 0;
    int wrong = 0;
    for (final Question q in widget.questions) {
      final int? c = _correct[q.id];
      if (c == null || !_answers.containsKey(q.id)) continue;
      if (_answers[q.id] == c) {
        right++;
      } else {
        wrong++;
      }
    }
    if (right + wrong == 0) return '';
    return tr('সঠিক ${numStr(right)} · ভুল ${numStr(wrong)}',
        'Correct ${numStr(right)} · Wrong ${numStr(wrong)}');
  }

  int get _answeredCount {
    int n = 0;
    for (final Question q in widget.questions) {
      if (_answers.containsKey(q.id) || _done.contains(q.id)) n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(widget.title),
        actions: <Widget>[themeModeTopButton(), fontSizeTopButton()],
      ),
      body: Column(
        children: <Widget>[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: kPrimary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    tr(
                            'উত্তর দিয়েছ ${numStr(_answeredCount)} / '
                                '${numStr(widget.questions.length)}টি',
                            'Answered ${numStr(_answeredCount)} / '
                                '${numStr(widget.questions.length)}') +
                        '${_feedbackSummary.isEmpty ? '' : ' · $_feedbackSummary'}',
                    style: TextStyle(
                      color: kOnPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _answers.clear();
                    _done.clear();
                  }),
                  child: Text(
                    tr('আবার শুরু', 'Restart'),
                    style: TextStyle(color: kAmber),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: widget.questions.isEmpty
                ? Center(
                    child: Text(
                      tr('প্র্যাকটিস করার মতো প্রশ্ন নেই',
                          'No questions to practice'),
                      style: TextStyle(color: kMuted),
                    ),
                  )
                : ListView.builder(
                    cacheExtent: 600,
                    padding: const EdgeInsets.all(16),
                    itemCount: _flatItems.length,
                    itemBuilder: (BuildContext context, int i) {
                      final (
                        StimulusMcqGroup? group,
                        Question? qOrNull,
                        int number
                      ) = _flatItems[i];
                      if (group != null) {
                        return stimulusHeaderCard(<int>[
                          for (int k = 0; k < group.questions.length; k++)
                            number + k,
                        ], group.stimulus);
                      }
                      final Question q = qOrNull!;
                      final List<String> letters =
                          optionLettersForSubject(q.subject);
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              questionStemBlock(
                                  number,
                                  _stemOverride[q.id] == null
                                      ? q
                                      : q.copyWith(stem: _stemOverride[q.id]),
                                  TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w600,
                                    color: kInk,
                                    height: 1.45,
                                  )),
                              if (q.options.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 10),
                                LayoutBuilder(
                                  builder: (BuildContext context,
                                          BoxConstraints box) =>
                                      Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: List<Widget>.generate(
                                      q.options.length,
                                      (int j) {
                                        final bool on = _answers[q.id] == j;
                                        final int? correct = _correct[q.id];
                                        final bool answered =
                                            _answers.containsKey(q.id);
                                        final bool isCorrectOpt =
                                            answered && correct == j;
                                        final bool isWrongPick = on &&
                                            correct != null &&
                                            correct != j;
                                        final String letter = j < letters.length
                                            ? letters[j]
                                            : numStr(j + 1);
                                        return InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () => setState(
                                              () => _answers[q.id] = j),
                                          child: Container(
                                            width: mcqOptionWidth(
                                                q.options, box.maxWidth,
                                                fontSize: 13),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isCorrectOpt
                                                  ? kGoodBg
                                                  : isWrongPick
                                                      ? kBadBg
                                                      : on
                                                          ? kAmberSoft
                                                          : kSoft,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                10,
                                              ),
                                              border: Border.all(
                                                color: isCorrectOpt
                                                    ? kGood
                                                    : isWrongPick
                                                        ? kBad
                                                        : on
                                                            ? kAmber
                                                            : kBorder,
                                                width:
                                                    on || isCorrectOpt ? 2 : 1,
                                              ),
                                            ),
                                            child: Row(
                                              children: <Widget>[
                                                optionCircleLetter(letter,
                                                    filled: on),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: MathText(
                                                    q.options[j],
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: kInk,
                                                      fontWeight: on
                                                          ? FontWeight.w800
                                                          : FontWeight.normal,
                                                    ),
                                                  ),
                                                ),
                                                if (isCorrectOpt)
                                                  Icon(Icons.check_circle,
                                                      size: 17, color: kGood),
                                                if (isWrongPick)
                                                  Icon(Icons.cancel,
                                                      size: 17, color: kBad),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ] else ...<Widget>[
                                const SizedBox(height: 8),
                                Row(
                                  children: <Widget>[
                                    Checkbox(
                                      value: _done.contains(q.id),
                                      activeColor: kAmber,
                                      checkColor: kPrimary,
                                      onChanged: (bool? v) {
                                        setState(() {
                                          if (v == true) {
                                            _done.add(q.id);
                                          } else {
                                            _done.remove(q.id);
                                          }
                                        });
                                      },
                                    ),
                                    Expanded(
                                      child: Text(
                                        tr('খাতায় লিখে প্র্যাকটিস শেষ',
                                            'Written in notebook, practice done'),
                                        style: TextStyle(color: kPrimary),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (_answers.containsKey(q.id) &&
                                  _correct[q.id] != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    _answers[q.id] == _correct[q.id]
                                        ? tr('✓ সঠিক উত্তর!',
                                            '✓ Correct answer!')
                                        : tr(
                                            '✗ ভুল হয়েছে, সঠিকটা সবুজে দেখানো হয়েছে।',
                                            '✗ Wrong — the correct one is shown in green.'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _answers[q.id] == _correct[q.id]
                                          ? kGood
                                          : kBad,
                                    ),
                                  ),
                                ),
                              if (q.answer.isNotEmpty ||
                                  q.type == 'cq' ||
                                  q.type == 'short')
                                AnswerToggle(
                                    answer: q.answer,
                                    explanation: q.explanation,
                                    question: q),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// উত্তর দেখুন/লুকান — বইয়ের উত্তর থাকলেই আসে। CQ-র উত্তর
/// database-এ না থাকলে file storage pack থেকে load হয়
/// (akter, ২০২৬-১২-২২: শুধু CQ উত্তর file storage-এ)।
class AnswerToggle extends StatefulWidget {
  const AnswerToggle(
      {super.key, required this.answer, this.explanation = '', this.question});
  final String answer;
  final String explanation;
  final Question? question;
  @override
  State<AnswerToggle> createState() => _AnswerToggleState();
}

class _AnswerToggleState extends State<AnswerToggle> {
  bool _show = false;
  bool _loading = false;
  String _loaded = '';

  String get _answer => widget.answer.isNotEmpty ? widget.answer : _loaded;

  Future<void> _toggle() async {
    if (!_show &&
        _answer.isEmpty &&
        widget.question != null &&
        (widget.question!.type == 'cq' || widget.question!.type == 'short')) {
      setState(() => _loading = true);
      await fillCqAnswersFromPack(<Question>[widget.question!]);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loaded = widget.question!.answer;
      });
    }
    if (mounted) setState(() => _show = !_show);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextButton.icon(
          onPressed: _loading ? null : _toggle,
          icon: Icon(_show ? Icons.visibility_off : Icons.visibility,
              size: 17, color: kPrimary),
          label: Text(
              _loading
                  ? tr('উত্তর আসছে...', 'Loading answer...')
                  : _show
                      ? tr('উত্তর লুকান', 'Hide answer')
                      : tr('উত্তর দেখুন', 'Show answer'),
              style: TextStyle(color: kPrimary, fontWeight: FontWeight.w700)),
        ),
        if (_show)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: kAmberSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: kAmber),
            ),
            // পূর্ণ সমাধান লম্বা হতে পারে — বাক্সের ভেতরেই স্ক্রল হবে।
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: SingleChildScrollView(
                child: MathText(
                    '${tr('উত্তর', 'Answer')}: ${_answer.isEmpty ? tr('এই প্রশ্নের উত্তর এখনো যোগ হয়নি।', 'Answer not added yet.') : displayOptionAnswer(widget.question == null ? _answer : rearrangeOrderOnly(widget.question!.chapter, widget.question!.stem, _answer), widget.question?.subject)}'
                    '${widget.explanation.isEmpty ? '' : '\n${tr('ব্যাখ্যা', 'Explanation')}: ${widget.explanation}'}',
                    answerSteps: true,
                    style: TextStyle(color: kInk, height: 1.45)),
              ),
            ),
          ),
      ],
    );
  }
}

/// A4 প্রশ্নপত্র preview — পৃষ্ঠা অনুযায়ী ভাগ, header editable ও সেভ থাকে।
class PaperPreviewScreen extends StatefulWidget {
  const PaperPreviewScreen({
    super.key,
    required this.title,
    required this.questions,
  });
  final String title;
  final List<Question> questions;
  @override
  State<PaperPreviewScreen> createState() => _PaperPreviewScreenState();
}

class _PaperPreviewScreenState extends State<PaperPreviewScreen> {
  // Header-এর default লেখা — user edit করলে সেভ হয়ে থাকে।
  final Map<String, String> _header = <String, String>{
    'institution': tr('প্রতিষ্ঠানের নাম', 'Institution name'),
    'exam': tr('মডেল টেস্ট', 'Model Test'),
    'subject': tr('বিষয়: গণিত', 'Subject: Math'),
    'classLine': tr('শ্রেণি: SSC', 'Class: SSC'),
    'time': tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours'),
    'marks': tr('পূর্ণমান: ১০০', 'Full marks: 100'),
    'date': tr('তারিখ: ', 'Date: '),
    'instructions': tr('নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
        'Instructions: Answer all questions.'),
    'footer': '',
  };
  final Map<String, bool> _showLine = <String, bool>{
    'institution': true,
    'exam': true,
    'subject': true,
    'classLine': true,
    'time': true,
    'marks': true,
    'date': false,
    'instructions': false,
    'footer': true,
  };
  bool _editingHeader = false;
  double _zoom = 1; // 1 = পুরো পেজ fit (Word-এর মতো)
  final Map<String, TextEditingController> _headerCtrls =
      <String, TextEditingController>{};
  PaperFormat _fmt = PaperFormat();
  bool _fmtLoaded = false;
  // English (Class 6–Intermediate) A4 default ১ কলাম;
  // saved column বাছাই অন্য subject-এর জন্য অক্ষত থাকে,
  // user নিজে column বদলালে তবেই সেটা সেভ হয়।
  late final bool _englishOneColumn =
      paperDefaultColumns(widget.questions) == 1;
  int _savedColumns = 2;
  bool _columnsChosen = false;

  Future<void> _saveFmt() async {
    if (_englishOneColumn && !_columnsChosen) {
      final int shown = _fmt.columns;
      _fmt.columns = _savedColumns;
      await _fmt.save();
      _fmt.columns = shown;
    } else {
      await _fmt.save();
    }
  }
  // Tap-spacing (প্রশ্ন ধরে আগের/পরের ফাঁক) — একবার load হয়,
  // বদলালে debounce করে সেভ হয়, pagination cache-ই ব্যবহার হয়
  // বলে প্রশ্ন বানানো slow হয় না।
  Map<String, List<double>> _spacing = <String, List<double>>{};
  String _spacingSig = '';
  Timer? _spacingSaveTimer;
  Timer? _fmtSaveTimer;

  void _refreshSpacingSig() {
    _spacingSig = <String>[
      for (final Question q in widget.questions)
        if (_spacing.containsKey(q.id))
          '${q.id}:${_spacing[q.id]![0]},${_spacing[q.id]![1]}',
    ].join('|');
  }

  void _saveSpacingDebounced() {
    _spacingSaveTimer?.cancel();
    _spacingSaveTimer = Timer(const Duration(milliseconds: 400), () {
      savePaperSpacing(_spacing);
    });
  }

  void _saveFmtDebounced() {
    _fmtSaveTimer?.cancel();
    _fmtSaveTimer = Timer(const Duration(milliseconds: 400), () {
      _saveFmt();
    });
  }

  @override
  void dispose() {
    _spacingSaveTimer?.cancel();
    _fmtSaveTimer?.cancel();
    // শেষ বদলটা যেন হারিয়ে না যায়।
    savePaperSpacing(_spacing);
    // Load শেষ হওয়ার আগেই screen বন্ধ হলে default (boardTag=true)
    // সেভ হয়ে user-এর বন্ধ করা বাছাই মুছে যেত — তাই guard।
    if (_fmtLoaded) _saveFmt();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (_englishOneColumn) _fmt.columns = 1;
    _header.addAll(paperHeaderDefaults(widget.questions));
    _loadHeader();
    // CQ উত্তর file storage pack থেকে (উত্তরমালার জন্য)।
    fillCqAnswersFromPack(widget.questions).then((int n) {
      if (mounted && n > 0) setState(() {});
    });
    PaperFormat.load().then((PaperFormat f) {
      if (mounted) {
        setState(() {
          _savedColumns = f.columns;
          if (_englishOneColumn && !_columnsChosen) f.columns = 1;
          _fmt = f;
          _fmtLoaded = true;
        });
      }
    });
    loadPaperSpacing().then((Map<String, List<double>> m) {
      if (!mounted || m.isEmpty) return;
      setState(() {
        _spacing = m;
        _refreshSpacingSig();
      });
    });
  }

  /// Preview-তে প্রশ্নে tap: শুধু ওই প্রশ্নের আগের/পরের ফাঁক
  /// (Word-এর paragraph spacing), প্রশ্নের লেখা বদলায় না।
  Future<void> _editQuestionSpacing(PaperBlock block) async {
    final Question q = block.q;
    List<double> cur =
        List<double>.from(_spacing[q.id] ?? const <double>[0, 0]);
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheet) {
            void apply(int idx, double v) {
              cur[idx] = v.clamp(0, 80);
              setSheet(() {});
              setState(() {
                if (cur[0] == 0 && cur[1] == 0) {
                  _spacing.remove(q.id);
                } else {
                  _spacing[q.id] = List<double>.from(cur);
                }
                _refreshSpacingSig();
              });
              _saveSpacingDebounced();
            }

            Widget row(String label, int idx) {
              return Row(
                children: <Widget>[
                  SizedBox(width: 92, child: Text(label)),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => apply(idx, cur[idx] - 2),
                  ),
                  Expanded(
                    child: Slider(
                      value: cur[idx].clamp(0, 60),
                      min: 0,
                      max: 60,
                      divisions: 30,
                      label: '${cur[idx].round()}',
                      onChanged: (double v) => apply(idx, v),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => apply(idx, cur[idx] + 2),
                  ),
                  SizedBox(
                      width: 44,
                      child: Text('${cur[idx].round()} pt',
                          textAlign: TextAlign.right)),
                ],
              );
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                        tr('প্রশ্ন ${numStr(block.serial)}-এর spacing',
                            'Spacing for question ${block.serial}'),
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: kPrimary)),
                    const SizedBox(height: 4),
                    Text(
                        tr('শুধু এই প্রশ্নের আগের/পরের ফাঁক বদলাবে, লেখা নয়। PDF-তেও একই থাকবে।',
                            'Only the space before/after this question changes, not its text. The PDF keeps it too.'),
                        style: TextStyle(fontSize: 12, color: kMuted)),
                    const SizedBox(height: 10),
                    row(tr('আগের ফাঁক', 'Before'), 0),
                    row(tr('পরের ফাঁক', 'After'), 1),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        TextButton(
                          onPressed: () {
                            apply(0, 0);
                            apply(1, 0);
                          },
                          child: Text(tr('আগের মতো করো', 'Reset')),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(tr('হয়েছে', 'Done')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    _spacingSaveTimer?.cancel();
    await savePaperSpacing(_spacing);
  }

  /// Custom Margin-এর একটা ঘর (inch)। বাংলা সংখ্যাও চলবে
  /// (০.৫), দশমিকের জায়গায় কমা হলেও চলবে।
  Timer? _numericTimer;

  Widget _marginField(TextEditingController ctrl, String label,
      void Function(double) onValue, void Function(VoidCallback) change,
      {double min = 0.2, double max = 2.0, String suffix = 'inch'}) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      onChanged: (String raw) {
        const String bn = '০১২৩৪৫৬৭৮৯';
        String t = raw.trim().replaceAll(',', '.');
        for (int d = 0; d < 10; d++) {
          t = t.replaceAll(bn[d], '$d');
        }
        final double? v = double.tryParse(t);
        if (v == null) return;
        // টাইপের প্রতিটা অক্ষরে pagination আবার হিসাব নয় —
        // একটু থামলেই apply হয়, তাই slow লাগে না।
        _numericTimer?.cancel();
        _numericTimer = Timer(const Duration(milliseconds: 350), () {
          if (mounted) change(() => onValue(v.clamp(min, max)));
        });
      },
    );
  }

  /// Word-এর মতো ফরম্যাট: ফন্ট, লাইন স্পেসিং, কলাম, অপশন, মার্জিন ইত্যাদি।
  /// বদলালেই preview বদলায় আর ফোনে সেভ হয় (PDF-ও একই ফরম্যাটে হয়)।
  Future<void> _editFormat() async {
    // Custom Margin-এর ঘর (inch) — controller sheet-এর বাইরে,
    // নইলে প্রতিটা rebuild-এ লেখা/কার্সর হারিয়ে যেত।
    String inchText(double v) =>
        v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    final TextEditingController lineSpacingCtrl =
        TextEditingController(text: inchText(_fmt.lineSpacingCustom));
    final Map<String, TextEditingController> marginCtrls =
        <String, TextEditingController>{
      'top': TextEditingController(text: inchText(_fmt.marginTopIn)),
      'bottom': TextEditingController(text: inchText(_fmt.marginBottomIn)),
      'left': TextEditingController(text: inchText(_fmt.marginLeftIn)),
      'right': TextEditingController(text: inchText(_fmt.marginRightIn)),
    };
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheet) {
            void change(VoidCallback fn) {
              fn();
              setSheet(() {});
              setState(() {});
              _saveFmtDebounced();
            }

            Widget seg<T>(String title, T value, Map<T, String> options,
                void Function(T) onPick) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: kPrimary)),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<T>(
                        showSelectedIcon: false,
                        segments: options.entries
                            .map((MapEntry<T, String> e) => ButtonSegment<T>(
                                value: e.key, label: Text(e.value)))
                            .toList(),
                        selected: <T>{value},
                        onSelectionChanged: (Set<T> v) =>
                            change(() => onPick(v.first)),
                      ),
                    ),
                  ],
                ),
              );
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.82,
                  child: Column(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 8, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(tr('প্রশ্নপত্রের ফরম্যাট', 'Paper format'),
                                style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: kPrimary)),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              seg<int>(
                                  tr('লেখার সাইজ', 'Font size'),
                                  _fmt.fontLevel,
                                  <int, String>{
                                    0: tr('ছোট', 'Small'),
                                    1: tr('মাঝারি', 'Medium'),
                                    2: tr('বড়', 'Large'),
                                  },
                                  (int v) => _fmt.fontLevel = v),
                              seg<int>(
                                  tr('লাইন স্পেসিং', 'Line spacing'),
                                  _fmt.lineLevel,
                                  <int, String>{
                                    0: tr('ঘন', 'Tight'),
                                    1: tr('স্বাভাবিক', 'Normal'),
                                    2: tr('ফাঁকা', 'Wide'),
                                    3: tr('Custom', 'Custom'),
                                  },
                                  (int v) => _fmt.lineLevel = v),
                              if (_fmt.customLineSpacing)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: _marginField(
                                            lineSpacingCtrl,
                                            tr('লাইন স্পেসিং (সংখ্যা)',
                                                'Line spacing (number)'),
                                            (double v) =>
                                                _fmt.lineSpacingCustom = v,
                                            change,
                                            min: 1.0,
                                            max: 2.5,
                                            suffix: ''),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(tr('১.০–২.৫, স্বাভাবিক ১.৪২',
                                          '1.0-2.5, normal 1.42')),
                                    ],
                                  ),
                                ),
                              seg<String>(
                                  tr('পৃষ্ঠার সাইজ', 'Page size'),
                                  _fmt.pageSize,
                                  <String, String>{
                                    'A4': 'A4',
                                    'A5': 'A5',
                                    'Letter': 'Letter',
                                    'Legal': 'Legal',
                                  },
                                  (String v) => _fmt.pageSize = v),
                              seg<int>(
                                  tr('কলাম', 'Columns'),
                                  _fmt.columns,
                                  <int, String>{
                                    1: tr('১ কলাম', '1 column'),
                                    2: tr('২ কলাম', '2 columns'),
                                    3: tr('৩ কলাম', '3 columns'),
                                    4: tr('৪ কলাম', '4 columns'),
                                  },
                                  (int v) {
                                    _columnsChosen = true;
                                    _savedColumns = v;
                                    _fmt.columns = v;
                                  }),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: kPrimary,
                                title: Text(tr(
                                    'কলামের মাঝে দাগ', 'Line between columns')),
                                value: _fmt.columnLine,
                                onChanged: (bool v) =>
                                    change(() => _fmt.columnLine = v),
                              ),
                              seg<int>(
                                  tr('অপশন সাজানো (এক সারিতে)',
                                      'Options per row'),
                                  _fmt.optionsPerRow,
                                  <int, String>{
                                    4: tr('৪টা', '4'),
                                    2: tr('২টা', '2'),
                                    1: tr('১টা', '1'),
                                  },
                                  (int v) => _fmt.optionsPerRow = v),
                              seg<int>(
                                  tr('মার্জিন (inch)', 'Margins (inch)'),
                                  _fmt.marginLevel,
                                  <int, String>{
                                    0: tr('কম ০.৪', 'Narrow 0.4'),
                                    1: tr('স্বাভাবিক ০.৫', 'Normal 0.5'),
                                    2: tr('বেশি ০.৭', 'Wide 0.7'),
                                    3: tr('Custom', 'Custom'),
                                  },
                                  (int v) => _fmt.marginLevel = v),
                              if (_fmt.customMargin)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                          tr('Custom Margin (inch) — Word-এর মতো',
                                              'Custom Margin (inch) — like Word'),
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: kPrimary)),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                              child: _marginField(
                                                  marginCtrls['top']!,
                                                  tr('উপরে (Top)', 'Top'),
                                                  (double v) =>
                                                      _fmt.marginTopIn = v,
                                                  change)),
                                          const SizedBox(width: 10),
                                          Expanded(
                                              child: _marginField(
                                                  marginCtrls['bottom']!,
                                                  tr('নিচে (Bottom)', 'Bottom'),
                                                  (double v) =>
                                                      _fmt.marginBottomIn = v,
                                                  change)),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                              child: _marginField(
                                                  marginCtrls['left']!,
                                                  tr('বামে (Left)', 'Left'),
                                                  (double v) =>
                                                      _fmt.marginLeftIn = v,
                                                  change)),
                                          const SizedBox(width: 10),
                                          Expanded(
                                              child: _marginField(
                                                  marginCtrls['right']!,
                                                  tr('ডানে (Right)', 'Right'),
                                                  (double v) =>
                                                      _fmt.marginRightIn = v,
                                                  change)),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                          tr('০.২ থেকে ২ inch পর্যন্ত। লেখা পেজের কিনারায় যাবে না।',
                                              'Between 0.2 and 2 inches. Text never touches the page edge.'),
                                          style: TextStyle(
                                              fontSize: 12, color: kMuted)),
                                    ],
                                  ),
                                ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: kPrimary,
                                title: Text(
                                    tr('প্রশ্ন Bold করো', 'Bold questions')),
                                value: _fmt.boldStem,
                                onChanged: (bool v) =>
                                    change(() => _fmt.boldStem = v),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: kPrimary,
                                title: Text(tr(
                                    'প্রশ্ন Italic করো', 'Italic questions')),
                                value: _fmt.italicStem,
                                onChanged: (bool v) =>
                                    change(() => _fmt.italicStem = v),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: kPrimary,
                                title: Text(tr('প্রশ্ন Underline করো',
                                    'Underline questions')),
                                value: _fmt.underlineStem,
                                onChanged: (bool v) =>
                                    change(() => _fmt.underlineStem = v),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: kPrimary,
                                title: Text(tr('পৃষ্ঠা নম্বর', 'Page numbers')),
                                value: _fmt.pageNumber,
                                onChanged: (bool v) =>
                                    change(() => _fmt.pageNumber = v),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: kPrimary,
                                title: Text(tr(
                                    'বোর্ড/সোর্স দেখাও', 'Show board/source')),
                                subtitle: Text(tr(
                                    'বন্ধ করলে preview ও PDF-তে প্রশ্নের পাশে বোর্ড/সোর্স ও সালের label আসবে না',
                                    'Off hides the board/source & year label beside questions in preview and PDF')),
                                value: _fmt.boardTag,
                                onChanged: (bool v) =>
                                    change(() => _fmt.boardTag = v),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(tr('হয়েছে', 'Done')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    for (final TextEditingController c in marginCtrls.values) {
      c.dispose();
    }
    lineSpacingCtrl.dispose();
    _fmtSaveTimer?.cancel();
    await _saveFmt();
  }

  Future<void> _loadHeader() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    bool changed = false;
    for (final String k in _header.keys.toList()) {
      final String? v = prefs.getString('examelia_header_$k');
      // বিষয়/শ্রেণি এই paper-এর প্রশ্ন থেকেই থাকবে।
      if ((k == 'subject' || k == 'classLine' || k == 'marks') &&
          widget.questions.isNotEmpty) {
        // show/hide prefs তবু আসবে, লেখা হিসাব থেকে।
        final bool? s2 = prefs.getBool('examelia_header_show_$k');
        if (s2 != null) {
          _showLine[k] = s2;
          changed = true;
        }
        continue;
      }
      if (v != null && (v.isNotEmpty || k == 'footer')) {
        _header[k] = v;
        changed = true;
      }
      final bool? s = prefs.getBool('examelia_header_show_$k');
      if (s != null) {
        _showLine[k] = s;
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  /// Header inline edit: preview-র উপরেই লাইনে click করে লেখা
  /// বদলানো যায়। Edit বাটন আবার চাপলে (✓) একই prefs key-তে সেভ
  /// হয়, তাই PDF/download-ও বদলানো লেখাই পায়। চোখের বাটনে
  /// লাইন দেখানো/লুকানো আগের মতোই থাকে।
  Future<void> _toggleHeaderEdit() async {
    // Scaled A4 পেজের ভেতরে ছোট field-এ tap করা যায় না, তাই
    // header edit আলাদা বড় ফর্মে (bottom sheet) হয়।
    for (final String k in _header.keys) {
      _headerCtrls[k]?.dispose();
      _headerCtrls[k] = TextEditingController(text: _header[k]);
    }
    final Map<String, String> labels = <String, String>{
      'institution': tr('প্রতিষ্ঠানের নাম', 'Institution'),
      'exam': tr('পরীক্ষার নাম', 'Exam name'),
      'subject': tr('বিষয়', 'Subject'),
      'classLine': tr('শ্রেণি', 'Class'),
      'time': tr('সময়', 'Time'),
      'marks': tr('পূর্ণমান', 'Full marks'),
      'date': tr('তারিখ', 'Date'),
      'instructions': tr('নির্দেশনা', 'Instructions'),
      'footer': tr('Footer (পৃষ্ঠার নিচে)', 'Footer'),
    };
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.85,
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(tr('Header / Footer edit', 'Edit header/footer'),
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: kPrimary)),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              Navigator.of(sheetContext).pop(false),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                      children: <Widget>[
                        for (final String k in _header.keys)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: TextField(
                                    controller: _headerCtrls[k],
                                    decoration: InputDecoration(
                                        labelText: labels[k] ?? k),
                                  ),
                                ),
                                IconButton(
                                  tooltip: _showLine[k]!
                                      ? tr('লাইন লুকাও', 'Hide line')
                                      : tr('লাইন দেখাও', 'Show line'),
                                  icon: Icon(
                                      _showLine[k]!
                                          ? Icons.visibility
                                          : Icons.visibility_off,
                                      color: kMuted),
                                  onPressed: () => setSheet(
                                      () => _showLine[k] = !_showLine[k]!),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      icon: const Icon(Icons.save),
                      label: Text(tr('Header সেভ করো', 'Save header')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in _header.keys) {
      _header[k] = _headerCtrls[k]?.text.trim() ?? _header[k]!;
      await prefs.setString('examelia_header_$k', _header[k]!);
      await prefs.setBool('examelia_header_show_$k', _showLine[k]!);
    }
    if (mounted) {
      setState(() => _editingHeader = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Header সেভ হয়েছে ✓', 'Header saved ✓'))));
    }
  }

  /// একটা header লাইন: সাধারণ অবস্থায় কাগজের লেখা, edit mode-এ
  /// একই জায়গায় inline text field + দেখানো/লুকানোর চোখ।
  Widget _headerLine(String key, TextStyle style,
      {TextAlign align = TextAlign.start, bool expand = false}) {
    if (!_editingHeader) {
      if (!_showLine[key]!) return const SizedBox.shrink();
      return Text(_header[key]!, textAlign: align, style: style);
    }
    final Widget field = TextField(
      controller: _headerCtrls[key],
      textAlign: align,
      style: style.copyWith(
          color: _showLine[key]! ? Colors.black : Colors.black38),
      decoration: InputDecoration(
        hintText: key == 'footer'
            ? tr('Footer লেখো (পৃষ্ঠার নিচে)', 'Write footer (page bottom)')
            : tr('এখানে লেখো', 'Write here'),
        filled: true,
        fillColor: kAmberSoft,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: kPrimary.withValues(alpha: 0.5)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: kPrimary.withValues(alpha: 0.5)),
        ),
      ),
    );
    final Widget row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: <Widget>[
        if (expand) Expanded(child: field) else Flexible(child: field),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: _showLine[key]!
              ? tr('লাইন লুকাও', 'Hide line')
              : tr('লাইন দেখাও', 'Show line'),
          icon: Icon(_showLine[key]! ? Icons.visibility : Icons.visibility_off,
              size: 18, color: kMuted),
          onPressed: () => setState(() => _showLine[key] = !_showLine[key]!),
        ),
      ],
    );
    return row;
  }

  /// Preview আর PDF একই pagination; format/header বদলালে আবার
  /// হিসাব হয়। Header-এর উচ্চতা PDF-এর মতোই ধরা হয়, নাহলে
  /// preview-তে এক পেজ, PDF-তে দুই পেজ হতো।
  String _pagesSig = '';
  List<List<List<PaperBlock>>>? _pagesCache;

  List<List<List<PaperBlock>>> get _pages {
    final String sig =
        '${widget.questions.length}|${widget.questions.isEmpty ? '' : widget.questions.first.id}|${widget.questions.isEmpty ? '' : widget.questions.last.id}|${_fmt.columns}|${_fmt.fontLevel}|${_fmt.lineLevel}|${_fmt.marginLevel}|${_fmt.marginTopIn}|${_fmt.marginBottomIn}|${_fmt.marginLeftIn}|${_fmt.marginRightIn}|${_fmt.pageSize}|${_fmt.boardTag}|${_fmt.boldStem}|${_fmt.italicStem}|${_fmt.underlineStem}|${_fmt.optionsPerRow}|${_fmt.columnLine}|${_fmt.lineSpacingCustom}|${_header.values.join('|')}|${_showLine.values.join(',')}|$_spacingSig';
    if (_pagesCache != null && sig == _pagesSig) return _pagesCache!;
    _pagesSig = sig;
    return _pagesCache = paperFlowPaginate(widget.questions, _fmt,
        headerHeight: paperHeaderHeight(_header, show: _showLine),
        hasFooter: _showLine['footer']! && _header['footer']!.isNotEmpty,
        spacing: _spacing);
  }

  Future<void> _download(
      {bool printMode = false,
      bool omr = false,
      bool answerKeyOnly = false}) async {
    if (_editingHeader) await _toggleHeaderEdit();
    if (!mounted) return;
    // Preview-তে যা দেখা যাচ্ছে PDF-তেও হুবহু তাই: toggle-এর
    // বাছাই সরাসরি পাঠানো হয়, prefs save/load-এর race-এ
    // বন্ধ করা বোর্ড/সোর্স PDF-তে ফিরে আসবে না।
    _fmtSaveTimer?.cancel();
    if (_fmtLoaded) {
      try {
        await _saveFmt().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (!mounted) return;
    await downloadPaper(context,
        title: widget.title,
        questions: widget.questions,
        includeAnswers: false,
        printMode: printMode,
        omr: omr,
        answerKeyOnly: answerKeyOnly,
        // Preview-তে edit করা header এই paper-এর PDF-তেই যাবে;
        // পরের paper-এ বিষয়/শ্রেণি/পূর্ণমান আবার হিসাব হবে।
        headerOverride: <String, String>{
          for (final String k in _header.keys)
            k: (_showLine[k] ?? true) ? _header[k]! : '',
        },
        formatOverride: _fmt.copy());
  }

  @override
  Widget build(BuildContext context) {
    final List<List<List<PaperBlock>>> pages = _pages;
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(widget.title),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
            tooltip: tr('ছোট করো (পুরো পেজ)', 'Zoom out (fit page)'),
            icon: const Icon(Icons.zoom_out),
            onPressed: _zoom <= 1
                ? null
                : () => setState(() => _zoom = (_zoom - 0.5).clamp(1.0, 3.0)),
          ),
          IconButton(
            tooltip: tr('বড় করো', 'Zoom in'),
            icon: const Icon(Icons.zoom_in),
            onPressed: _zoom >= 3
                ? null
                : () => setState(() => _zoom = (_zoom + 0.5).clamp(1.0, 3.0)),
          ),
          IconButton(
            tooltip: tr('ফরম্যাট', 'Format'),
            icon: Icon(Icons.text_format),
            onPressed: _editFormat,
          ),
          IconButton(
            tooltip: _editingHeader
                ? tr('Header সেভ করো', 'Save header')
                : tr('Header edit (কাগজের উপরেই)', 'Edit header inline'),
            icon: Icon(_editingHeader ? Icons.check_circle : Icons.edit_note,
                color: _editingHeader ? kPrimary : null),
            onPressed: _toggleHeaderEdit,
          ),
          IconButton(
            tooltip: tr('PDF Download', 'Download PDF'),
            icon: Icon(Icons.download_outlined),
            onPressed: widget.questions.isEmpty ? null : () => _download(),
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.questions.isEmpty
                        ? null
                        : () => _download(printMode: true),
                    icon: const Icon(Icons.print_outlined),
                    label: Text(tr('Print করো', 'Print')),
                  ),
                ),
                // OMR প্রশ্নপত্র/উত্তরমালায় default বন্ধ —
                // Settings → Exam Settings থেকে চালু করলেই
                // আসবে। Home-এর OMR সবসময় চালু।
                if (Store.instance.omrInPaper) ...<Widget>[
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.questions
                              .where((Question q) => q.type == 'mcq')
                              .isEmpty
                          ? null
                          : () => showOmrGenerate(context,
                              fixedCount: widget.questions
                                  .where((Question q) => q.type == 'mcq')
                                  .length,
                              paperQuestions: widget.questions,
                              title: widget.title),
                      icon: const Icon(Icons.radio_button_checked),
                      label: const Text('Generate'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed:
                        widget.questions.isEmpty ? null : () => _download(),
                    icon: Icon(Icons.download_outlined),
                    label: Text(tr('প্রশ্নপত্র PDF Download',
                        'Download question paper PDF')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.questions.isEmpty
                        ? null
                        : () => _download(answerKeyOnly: true),
                    icon: Icon(Icons.fact_check_outlined),
                    label: Text(tr('উত্তরমালা PDF', 'Answer key PDF')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      // Word-এর মতো: ধূসর canvas-এর ওপর পুরো A4 পেজ ভাসে,
      // zoom-out fit-page-এ কোনো অংশ কাটা পড়ে না। পেজ আসল
      // 794x1123 অনুপাতে তৈরি হয়ে screen অনুযায়ী scale হয়,
      // তাই ২ কলামেও লেখা চাপা/কাটা দেখায় না।
      body: Container(
        color: modeColor(const Color(0xFFDDE3E0), const Color(0xFF1A2422)),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            double scale = paperPreviewScale(
              viewportWidth: constraints.maxWidth,
              viewportHeight: constraints.maxHeight,
              format: _fmt,
              zoom: _zoom,
            );
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: pages.length,
              itemBuilder: (BuildContext context, int pi) {
                final List<List<PaperBlock>> page = pages[pi];
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: max(constraints.maxWidth, _fmt.previewWidth * scale),
                    child: Center(
                      child: Container(
                        width: _fmt.previewWidth * scale,
                        height: _fmt.previewHeight * scale,
                        margin: const EdgeInsets.only(bottom: 20),
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: MediaQuery(
                            data: MediaQuery.of(context)
                                .copyWith(textScaler: TextScaler.noScaling),
                            child: SizedBox(
                              width: _fmt.previewWidth,
                              height: _fmt.previewHeight,
                              child: Container(
                                padding: _fmt.pagePadding,
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  borderRadius:
                                      BorderRadius.all(Radius.circular(4)),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                        color: Color(0x33000000),
                                        blurRadius: 12,
                                        offset: Offset(0, 4)),
                                  ],
                                ),
                                child: Stack(
                                  children: <Widget>[
                                    if (_fmt.watermark.trim().isNotEmpty)
                                      Positioned.fill(
                                          child: paperWatermark(
                                              _fmt.watermark.trim())),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        if (_editingHeader && pi == 0)
                                          Container(
                                            margin: const EdgeInsets.only(
                                                bottom: 10),
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                                color: kAmberSoft,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                    color: kPrimary)),
                                            child: Text(
                                                tr('✏️ Header/Footer edit চলছে — হলুদ বাক্সগুলোতে লেখো, শেষে উপরের ✓ চাপো। Footer পৃষ্ঠার একদম নিচে।',
                                                    '✏️ Editing header/footer — write in the yellow boxes, tap ✓ above to save. Footer is at the page bottom.'),
                                                style: TextStyle(
                                                    color: kPrimary,
                                                    fontWeight:
                                                        FontWeight.w700)),
                                          ),
                                        if (pi == 0)
                                          paperHeaderWidget(_header,
                                              show: _showLine),
                                        paperFlowPageBody(
                                          columns: page,
                                          f: _fmt,
                                          onBlockTap: _editingHeader
                                              ? null
                                              : _editQuestionSpacing,
                                          bodyHeight: paperUsableHeight(_fmt,
                                              firstPage: pi == 0,
                                              headerHeight: paperHeaderHeight(
                                                  _header,
                                                  show: _showLine),
                                              hasFooter: _showLine['footer']! &&
                                                  _header['footer']!
                                                      .isNotEmpty),
                                        ),
                                        const Spacer(),
                                        const SizedBox(height: 10),
                                        if (pi == 0)
                                          _headerLine(
                                              'footer',
                                              const TextStyle(
                                                  color: Colors.black,
                                                  fontSize: 12),
                                              align: TextAlign.center,
                                              expand: true)
                                        else if (_showLine['footer']! &&
                                            _header['footer']!.isNotEmpty)
                                          Text(_header['footer']!,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                  color: Colors.black,
                                                  fontSize: 12)),
                                        if (_fmt.pageNumber)
                                          Text(
                                              // English paper-এর footer
                                              // English-এই (2026-12-27-br),
                                              // UI ভাষা যাই হোক।
                                              (_header['subject'] ?? '')
                                                      .toLowerCase()
                                                      .contains('english')
                                                  ? 'Page ${pi + 1} / ${pages.length}'
                                                  : tr(
                                                      'পৃষ্ঠা ${numStr(pi + 1)} / ${numStr(pages.length)}',
                                                      'Page ${numStr(pi + 1)} / ${numStr(pages.length)}'),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                  fontSize: 11, color: kMuted)),
                                      ],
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
              },
            );
          },
        ),
      ),
    );
  }
}

/// উত্তরমালা — সেটের যেসব প্রশ্নের উত্তর আছে শুধু সেগুলো।
class AnswerKeyScreen extends StatefulWidget {
  const AnswerKeyScreen({
    super.key,
    required this.title,
    required this.questions,
  });
  final String title;
  final List<Question> questions;
  @override
  State<AnswerKeyScreen> createState() => _AnswerKeyScreenState();
}

class _AnswerKeyScreenState extends State<AnswerKeyScreen> {
  bool _paperBoardTag = true;

  @override
  void initState() {
    super.initState();
    PaperFormat.load().then((PaperFormat f) {
      if (mounted && f.boardTag != _paperBoardTag) {
        setState(() => _paperBoardTag = f.boardTag);
      }
    });
    // CQ উত্তর file storage pack থেকে (database-এ ফাঁকা থাকলে)।
    fillCqAnswersFromPack(widget.questions).then((int n) {
      if (mounted && n > 0) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final String title = widget.title;
    final List<Question> questions = widget.questions;
    final List<Question> withAnswers =
        questions.where((Question q) => q.answer.isNotEmpty).toList();
    // ফাঁকা উত্তরও নম্বরসহ দেখাবে — নম্বরে ফাঁক নয়।
    final List<Question> shown = questions;
    return Scaffold(
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('$title · উত্তরমালা', '$title · Answer key')),
        actions: <Widget>[
          fontSizeTopButton(),
          IconButton(
            tooltip: tr('উত্তরমালা PDF Download', 'Download answer key PDF'),
            icon: Icon(Icons.download_outlined),
            onPressed: withAnswers.isEmpty
                ? null
                : () => downloadPaper(context,
                    title: title, questions: questions, answerKeyOnly: true),
          ),
        ],
      ),
      body: withAnswers.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  tr('এই সেটের কোনো প্রশ্নের উত্তর বইয়ে দেওয়া নেই।',
                      'No answers are given in the book for this set’s questions.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kMuted, height: 1.5),
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: shown.length,
              itemBuilder: (BuildContext context, int i) {
                final Question q = shown[i];
                final int n = i + 1;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        questionStemBlock(
                            n,
                            q,
                            TextStyle(
                                color: kInk, fontSize: 16.5, height: 1.45),
                            // Settings → Exam Settings toggle:
                            // উত্তরমালায় বোর্ডের নাম দেখাবে কিনা।
                            showSourceTag: Store.instance.answerKeyBoardName &&
                                _paperBoardTag),
                        const SizedBox(height: 6),
                        MathText(
                            q.answer.isEmpty
                                ? '${tr('উত্তর', 'Answer')}: ${tr('উত্তর নেই', 'No answer')}'
                                : '${tr('উত্তর', 'Answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}',
                            answerSteps: true,
                            style: TextStyle(
                                color: kInk,
                                fontWeight: FontWeight.w700,
                                height: 1.45)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// v4: Settings, Search, Auto-question, Self-test (daricomma ধাঁচে, offline)
// ---------------------------------------------------------------------------

/// OMR Generate (akter, ২০২৬-১২-২৪/২৫): auto নয় — icon/menu
/// চাপলে customize করে (প্রতিষ্ঠানের নাম Examelia-র বদলেও
/// দেওয়া যায়, পরীক্ষার নাম/বিষয়/তারিখ/সেট, বাংলা/English,
/// প্রশ্ন সংখ্যা) Generate চাপলেই সঙ্গে সঙ্গে app-এর ভিতরে
/// OMR preview খোলে, সেখানকার Download icon/button-এ
/// offline PDF download হয়। Paper থেকে এলে সংখ্যা নিজে নিজে
/// প্রশ্নপত্রের আসল MCQ সংখ্যা হয় (যেমন ৩৭), তবে চাইলে
/// বদলানোও যায়।
///
/// Generate → preview SYNCHRONOUS (২০২৬-১২-২৫ fix): আগে
/// dialog বন্ধ হয়ে downloadPaperPdf-এর _loadHeader/
/// PaperFormat.load await-এ আটকে/throw হয়ে Home-এ ফিরে
/// যেত, preview/download/error কিছুই আসত না। এখন
/// NavigatorState dialog-এর আগেই ধরা, Generate চাপের একই
/// callback-এ dialog pop + pushOmrPreview — মাঝখানে কোনো
/// await/prefs load নেই। Fail হলে OMR-GEN-<type> code-সহ
/// চোখে দেখা error।
Future<void> showOmrGenerate(
  BuildContext context, {
  int? fixedCount,
  List<Question>? paperQuestions,
  String title = 'OMR',
}) async {
  final NavigatorState navigator = Navigator.of(context);
  final int paperMcq =
      paperQuestions == null ? 0 : omrPaperMcqCount(paperQuestions);
  final int initialCount = paperMcq > 0 ? paperMcq : (fixedCount ?? 30);
  try {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => _OmrGenerateDialog(
        initialCount: initialCount,
        paperMcq: paperMcq,
        initialEnglish: isEn,
        onGenerate: (OmrOptions options) {
          // Dialog pop হয়ে গেছে; একই synchronous callback-এ
          // preview push — কোনো await নেই।
          try {
            pushOmrPreview(
              navigator,
              title: title,
              questions: paperQuestions ?? const <Question>[],
              omrOptions: options,
            );
          } catch (e) {
            ScaffoldMessenger.of(navigator.context).showSnackBar(
              SnackBar(
                content: Text(tr(
                    'OMR preview খোলা যায়নি — আবার চেষ্টা করো (OMR-GEN-${e.runtimeType})',
                    'Could not open the OMR preview — please try again (OMR-GEN-${e.runtimeType})')),
              ),
            );
          }
        },
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(
              'OMR খোলা যায়নি — আবার চেষ্টা করো (OMR-GEN-${e.runtimeType})',
              'Could not open OMR — please try again (OMR-GEN-${e.runtimeType})')),
        ),
      );
    }
  }
}

/// OMR customize dialog — controller-গুলো এই State-এর, route
/// সরলেই dispose হয় (আগে কখনো dispose হতো না)।
class _OmrGenerateDialog extends StatefulWidget {
  const _OmrGenerateDialog({
    required this.initialCount,
    required this.paperMcq,
    required this.initialEnglish,
    required this.onGenerate,
  });
  final int initialCount;
  final int paperMcq;
  final bool initialEnglish;
  final void Function(OmrOptions options) onGenerate;

  @override
  State<_OmrGenerateDialog> createState() => _OmrGenerateDialogState();
}

class _OmrGenerateDialogState extends State<_OmrGenerateDialog> {
  final TextEditingController _institution =
      TextEditingController(text: 'Examelia');
  final TextEditingController _examName = TextEditingController();
  final TextEditingController _subject = TextEditingController();
  final TextEditingController _date = TextEditingController();
  final TextEditingController _setLabel = TextEditingController();
  // প্রশ্ন সংখ্যা শুধু stepper-এ ৩০/৪০/৫০ (akter,
  // ২০২৬-১২-২৫) — টাইপ করে সংখ্যা দেওয়া যাবে না।
  late int _countStop = snapOmrCount(widget.initialCount);
  late bool _english = widget.initialEnglish;
  String? _error;

  @override
  void dispose() {
    _institution.dispose();
    _examName.dispose();
    _subject.dispose();
    _date.dispose();
    _setLabel.dispose();
    super.dispose();
  }

  void _generate() {
    final OmrOptions options;
    try {
      final int n = _countStop;
      options = OmrOptions(
        institution: _institution.text.trim(),
        examName: _examName.text.trim(),
        subject: _subject.text.trim(),
        date: _date.text.trim(),
        setLabel: _setLabel.text.trim(),
        english: _english,
        // Dialog-এর সংখ্যাই শেষ কথা (paper-এ auto ৩৭, edit-ও
        // করা যায়) — null দিলে paper_pdf আবার filter করে
        // সংখ্যা কমিয়ে ফেলতে পারত।
        count: n,
      );
    } catch (e) {
      // Dialog-এর ভিতরেই code-সহ error, চুপচাপ বন্ধ নয়।
      setState(() => _error = tr(
          'OMR বানানো যায়নি — আবার চেষ্টা করো (OMR-GEN-${e.runtimeType})',
          'Could not generate the OMR — please try again (OMR-GEN-${e.runtimeType})'));
      return;
    }
    Navigator.of(context).pop();
    widget.onGenerate(options);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(tr('OMR শিট বানাও', 'Generate OMR sheet')),
          // Build marker: screenshot দেখলেই বোঝা যাবে নতুন
          // OMR code ফোনে পৌঁছেছে কিনা।
          Text(
            'OMR v2026.12.25',
            style: TextStyle(fontSize: 11, color: kMuted),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
          TextField(
              controller: _institution,
              decoration: InputDecoration(
                  labelText: tr(
                      'প্রতিষ্ঠান / Header নাম', 'Institution / header name'))),
          TextField(
              controller: _examName,
              decoration:
                  InputDecoration(labelText: tr('পরীক্ষার নাম', 'Exam name'))),
          TextField(
              controller: _subject,
              decoration: InputDecoration(labelText: tr('বিষয়', 'Subject'))),
          Row(children: <Widget>[
            Expanded(
                child: TextField(
                    controller: _date,
                    decoration:
                        InputDecoration(labelText: tr('তারিখ', 'Date')))),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
                    controller: _setLabel,
                    decoration:
                        InputDecoration(labelText: tr('সেট কোড', 'Set code')))),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(tr('প্রশ্ন সংখ্যা', 'Number of questions'),
                style: TextStyle(
                    color: kMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              IconButton.filledTonal(
                tooltip: tr('কমাও', 'Decrease'),
                onPressed: _countStop <= kOmrCountStops.first
                    ? null
                    : () => setState(() => _countStop =
                        kOmrCountStops[kOmrCountStops.indexOf(_countStop) - 1]),
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 72,
                child: Text(numStr(_countStop),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: kInk,
                        fontSize: 22,
                        fontWeight: FontWeight.w900)),
              ),
              IconButton.filledTonal(
                tooltip: tr('বাড়াও', 'Increase'),
                onPressed: _countStop >= kOmrCountStops.last
                    ? null
                    : () => setState(() => _countStop =
                        kOmrCountStops[kOmrCountStops.indexOf(_countStop) + 1]),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          Text(
            tr('সর্বনিম্ন ৩০, সর্বোচ্চ ৫০', 'Minimum 30, maximum 50'),
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.red, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          if (widget.paperMcq > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                tr('প্রশ্নপত্রে MCQ ${numStr(widget.paperMcq)}টা',
                    'Paper has ${widget.paperMcq} MCQ'),
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('বাংলা')),
              ButtonSegment<bool>(value: true, label: Text('English')),
            ],
            selected: <bool>{_english},
            onSelectionChanged: (Set<bool> v) =>
                setState(() => _english = v.first),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(_error!,
                style: const TextStyle(color: Colors.red, height: 1.35)),
          ],
        ]),
      ),
      actions: <Widget>[
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('বাতিল', 'Cancel'))),
        ElevatedButton.icon(
          onPressed: _generate,
          icon: const Icon(Icons.auto_awesome_outlined),
          label: const Text('Generate'),
        ),
      ],
    );
  }
}

/// হোম/সেট ট্যাবের উপরে দ্রুত যাওয়ার আইকন কার্ড।
class QuickActions extends StatelessWidget {
  const QuickActions({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String label, Color color, Widget screen) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => screen),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kBorder),
            ),
            child: Column(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(height: 6),
                Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: kInk)),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Row(
        children: <Widget>[
          item(Icons.search, tr('প্রশ্ন খুঁজো', 'Search questions'), kSky,
              const SearchScreen()),
          const SizedBox(width: 8),
          item(
              Icons.auto_awesome,
              tr('Auto প্রশ্ন', 'Auto questions'),
              modeColor(const Color(0xFF9A5B72), const Color(0xFFE8B7C8)),
              const AutoQuestionScreen()),
          const SizedBox(width: 8),
          item(Icons.timer, 'Self Test', kAmber, const SelfTestSetupScreen()),
          const SizedBox(width: 8),
          item(
              Icons.live_tv, 'Live Exam', kPrimary, const LiveExamHomeScreen()),
        ],
      ),
    );
  }
}

/// Settings — ফন্ট ছোট-বড়, White / Dark / AMOLED mode।
/// Settings category অনুযায়ী সাজানো (akter, ২০২৬-১২-২৪):
/// সাধারণ, Exam Settings, Privacy, About — category-তে tap
/// করলে ভেতরের setting-গুলো খোলে। আগের সব item-ই আছে,
/// শুধু category-র ভেতরে গোছানো।
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget categoryTile(
        IconData icon, String title, String sub, Widget Function() page) {
      return Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: kSoft,
            child: Icon(icon, color: kPrimary),
          ),
          title: Text(title,
              style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          subtitle: Text(sub),
          trailing: Icon(Icons.chevron_right, color: kMuted),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => page()),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: const Text('Settings'),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              categoryTile(
                Icons.tune,
                tr('সাধারণ', 'General'),
                tr('ভাষা, Theme, ফন্টের আকার', 'Language, theme, font size'),
                () => _SettingsCategoryScreen(
                  title: tr('সাধারণ', 'General'),
                  children: _generalSettings,
                ),
              ),
              categoryTile(
                Icons.assignment_outlined,
                tr('Exam Settings (পরীক্ষার সেটিংস)', 'Exam Settings'),
                tr('প্রশ্নপত্র, উত্তরমালা, watermark',
                    'Question paper, answer key, watermark'),
                () => _SettingsCategoryScreen(
                  title: tr('Exam Settings', 'Exam Settings'),
                  children: _examSettings,
                ),
              ),
              categoryTile(
                Icons.lock_outline,
                'Privacy',
                tr('Password বদলাও', 'Change password'),
                () => _SettingsCategoryScreen(
                  title: 'Privacy',
                  children: _privacySettings,
                ),
              ),
              categoryTile(
                Icons.info_outline,
                'About',
                'Examelia',
                () => const _SettingsCategoryScreen(
                  title: 'About',
                  children: _aboutSettings,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsCategoryScreen extends StatelessWidget {
  const _SettingsCategoryScreen({required this.title, required this.children});
  final String title;
  final List<Widget> Function(BuildContext context, Store store) children;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Store.instance,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          appBar: AppBar(
              leading: exameliaBackButton(context),
              title: Text(title),
              actions: <Widget>[fontSizeTopButton()]),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: children(context, Store.instance),
              ),
            ),
          ),
        );
      },
    );
  }
}

List<Widget> _generalSettings(BuildContext context, Store store) {
  Widget themeTile(String value, String title, String sub, IconData icon) {
    final bool on = store.themeName == value;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: on ? kAmberSoft : kSoft,
          child: Icon(icon, color: on ? kAmber : kPrimary),
        ),
        title: Text(title,
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(sub),
        trailing: on
            ? Icon(Icons.check_circle, color: kPrimary)
            : Icon(Icons.circle_outlined, color: kMuted),
        onTap: () => store.setTheme(value),
      ),
    );
  }

  Widget languageTile(String value, String title, String sub) {
    final bool on = store.language == value;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: on ? kAmberSoft : kSoft,
          child: Icon(Icons.language, color: on ? kAmber : kPrimary),
        ),
        title: Text(title,
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(sub),
        trailing: on
            ? Icon(Icons.check_circle, color: kPrimary)
            : Icon(Icons.circle_outlined, color: kMuted),
        onTap: () => store.setLanguage(value),
      ),
    );
  }

  return <Widget>[
    SectionTitle(tr('ভাষা', 'Language')),
    languageTile(
        'bn', 'বাংলা', tr('অ্যাপের লেখা বাংলায়', 'App text in Bengali')),
    languageTile(
        'en', 'English', tr('অ্যাপের লেখা English-এ', 'App text in English')),
    SectionTitle(tr('Theme (রঙের mode)', 'Theme')),
    themeTile(
        'white',
        'White mode',
        tr('নরম cream পটভূমি, দিনের বেলা পড়ার জন্য',
            'Soft cream background, for daytime reading'),
        Icons.light_mode),
    themeTile(
        'dark',
        'Dark mode',
        tr('গাঢ় সবুজ-কালো, চোখে আরাম', 'Deep green-black, easy on the eyes'),
        Icons.dark_mode),
    themeTile(
        'amoled',
        'AMOLED mode',
        tr('একদম কালো, ব্যাটারি সাশ্রয়ী', 'Pure black, saves battery'),
        Icons.brightness_1),
    SectionTitle(tr('ফন্টের আকার', 'Font size')),
    Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  tooltip: tr('ফন্ট ছোট করো', 'Decrease font size'),
                  icon: const Icon(Icons.text_decrease),
                  onPressed: () => store.setFontScale(store.fontScale - 0.05),
                ),
                Expanded(
                  child: Slider(
                    value: store.fontScale,
                    min: 0.90,
                    max: 1.65,
                    divisions: 15,
                    activeColor: kPrimary,
                    label: '${(store.fontScale * 100).round()}%',
                    onChanged: (double v) => store.setFontScale(v),
                  ),
                ),
                IconButton(
                  tooltip: tr('ফন্ট বড় করো', 'Increase font size'),
                  icon: const Icon(Icons.text_increase),
                  onPressed: () => store.setFontScale(store.fontScale + 0.05),
                ),
              ],
            ),
            const SizedBox(height: 6),
            MathText(
              tr('নমুনা: x² + 1/x² = 7 হলে, x³ + 1/x³ এর মান কত? ',
                      'Sample: if x² + 1/x² = 7, what is x³ + 1/x³? ') +
                  tr('√(16/9) আর 5/√3', '√(16/9) and 5/√3'),
              style: TextStyle(fontSize: 15, color: kInk),
            ),
          ],
        ),
      ),
    ),
  ];
}

List<Widget> _examSettings(BuildContext context, Store store) {
  return <Widget>[
    SectionTitle(tr('প্রশ্নপত্র', 'Question paper')),
    Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.edit_note, color: kPrimary),
        ),
        title: Text(tr('Header edit করো', 'Edit header'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr(
            'প্রতিষ্ঠান, পরীক্ষা, বিষয়, সময়, পূর্ণমান, তারিখ, নির্দেশনা — কোন লাইন দেখাবে বেছে নাও',
            'Institution, exam, subject, time, full marks, date, instructions — choose which lines to show')),
        trailing: Icon(Icons.chevron_right, color: kMuted),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const HeaderEditorScreen()),
        ),
      ),
    ),
    Card(
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: kAmberSoft,
          child: Icon(Icons.branding_watermark, color: kAmber),
        ),
        title: Text('Examelia watermark',
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr(
            'প্রশ্নপত্রে হালকা Examelia watermark (default চালু)। শুধু এখান থেকেই বদলানো যায়।',
            'Light Examelia watermark on papers (on by default). Change it only here.')),
        value: store.watermarkEnabled,
        activeThumbColor: kPrimary,
        onChanged: (bool v) => store.setWatermark(v),
      ),
    ),
    SectionTitle(tr('উত্তরমালা', 'Answer key')),
    Card(
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.fact_check_outlined, color: kPrimary),
        ),
        title: Text(
            tr('উত্তরমালায় বোর্ড/সোর্স দেখাও',
                'Show board/source in answer key'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr(
            'উত্তরমালায় (screen + PDF) প্রশ্নের পাশে বোর্ডের নাম ও সাল (default চালু)। বন্ধ করলে উত্তরমালায় বোর্ডের নাম আসবে না; প্রশ্নপত্র আগের মতোই থাকবে।',
            'Board name and year beside questions in the answer key (screen + PDF, on by default). Off hides it in the answer key only; the question paper stays as before.')),
        value: store.answerKeyBoardName,
        activeThumbColor: kPrimary,
        onChanged: (bool v) => store.setAnswerKeyBoardName(v),
      ),
    ),
    SectionTitle(tr('OMR শিট', 'OMR sheet')),
    Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.radio_button_checked, color: kPrimary),
        ),
        title: Text(tr('Home-এ OMR শিট', 'OMR sheet on Home'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr(
            'Home-এর OMR সবসময় চালু থাকবে — এটা বন্ধ করা যায় না।',
            'OMR on Home is always on — it cannot be turned off.')),
        trailing: Icon(Icons.check_circle, color: kPrimary),
      ),
    ),
    Card(
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.description_outlined, color: kPrimary),
        ),
        title: Text(
            tr('প্রশ্নপত্র/উত্তরমালায় OMR Generate',
                'OMR Generate in paper/answer key'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr(
            'প্রশ্নপত্র preview-তে OMR Generate বাটন (default বন্ধ)।',
            'OMR Generate button in the question paper preview (off by default).')),
        value: store.omrInPaper,
        activeThumbColor: kPrimary,
        onChanged: (bool v) => store.setOmrInPaper(v),
      ),
    ),
    Card(
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.bookmark_outline, color: kPrimary),
        ),
        title: Text(
            tr('সেভ করা সেটে OMR Generate', 'OMR Generate in saved sets'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr(
            'সেভ করা সেটের ভেতরে OMR Generate বাটন (default বন্ধ)।',
            'OMR Generate button inside a saved set (off by default).')),
        value: store.omrInSavedSet,
        activeThumbColor: kPrimary,
        onChanged: (bool v) => store.setOmrInSavedSet(v),
      ),
    ),
  ];
}

List<Widget> _privacySettings(BuildContext context, Store store) {
  return <Widget>[
    SectionTitle('Privacy'),
    Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.lock_outline, color: kPrimary),
        ),
        title: Text(tr('Password বদলাও', 'Change password'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr('বর্তমান password দিয়ে নতুন password set করো',
            'Set a new password using your current password')),
        trailing: Icon(Icons.chevron_right, color: kMuted),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
        ),
      ),
    ),
  ];
}

List<Widget> _aboutSettings(BuildContext context, Store store) {
  return <Widget>[
    SectionTitle('About'),
    Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kAmberSoft,
          child: Icon(Icons.school, color: kAmber),
        ),
        title: Text('Examelia',
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: Text(tr('Offline প্রশ্ন সেট বানানো ও প্র্যাকটিস অ্যাপ। ',
                'Offline question set maker and practice app. ') +
            tr('তোমার সেট আর অগ্রগতি তোমার account-এ সেভ থাকে।',
                'Your sets and progress stay saved in your account.')),
      ),
    ),
    // Developer information (akter, ২০২৬-১২-২১)।
    Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kSoft,
          child: Icon(Icons.developer_mode, color: kPrimary),
        ),
        title: Text(tr('Developer', 'Developer'),
            style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
        subtitle: const Text('rajonayed@gmail.com\n$kBuildMarker'),
      ),
    ),
  ];
}

/// Privacy — বর্তমান password যাচাই করে password বদলানো।
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _newPassword = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _newPassword.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _msg(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    if (_current.text.isEmpty) {
      _msg(tr('বর্তমান password দাও', 'Enter your current password'));
      return;
    }
    if (_newPassword.text.length < 6) {
      _msg(tr('নতুন password কমপক্ষে ৬ অক্ষরের দাও',
          'New password must be at least 6 characters'));
      return;
    }
    if (_newPassword.text != _confirm.text) {
      _msg(tr('দুটো নতুন password এক হয়নি — আবার লেখো',
          'The two new passwords do not match — try again'));
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthController.instance.changePassword(
        currentPassword: _current.text,
        newPassword: _newPassword.text,
      );
      if (!mounted) return;
      _msg(tr('Password বদলে গেছে ✓', 'Password changed ✓'));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) _msg(friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: true,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.lock_outline),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: const Text('Privacy'),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              SectionTitle(tr('Password বদলাও', 'Change password')),
              _field(_current, tr('বর্তমান Password', 'Current password')),
              _field(_newPassword, tr('নতুন Password', 'New password')),
              _field(
                  _confirm, tr('আবার নতুন Password', 'Confirm new password')),
              const SizedBox(height: 4),
              ElevatedButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(tr('Password বদলে ফেলো', 'Change password')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Header editor — লাইন toggle + live preview।
class HeaderEditorScreen extends StatefulWidget {
  const HeaderEditorScreen({super.key});
  @override
  State<HeaderEditorScreen> createState() => _HeaderEditorScreenState();
}

class _HeaderEditorScreenState extends State<HeaderEditorScreen> {
  static Map<String, String> get _labels => <String, String>{
        'institution': tr('প্রতিষ্ঠানের নাম', 'Institution name'),
        'exam': tr('পরীক্ষার নাম', 'Exam name'),
        'subject': tr('বিষয়', 'Subject'),
        'classLine': tr('শ্রেণি', 'Class'),
        'time': tr('সময়', 'Time'),
        'marks': tr('পূর্ণমান', 'Full marks'),
        'date': tr('তারিখ', 'Date'),
        'instructions': tr('নির্দেশনা', 'Instructions'),
        'footer': tr('Footer (পৃষ্ঠার নিচে)', 'Footer (page bottom)'),
      };
  static Map<String, String> get _defaults => <String, String>{
        'institution': tr('প্রতিষ্ঠানের নাম', 'Institution name'),
        'exam': tr('মডেল টেস্ট', 'Model Test'),
        'subject': tr('বিষয়: গণিত', 'Subject: Math'),
        'classLine': tr('শ্রেণি: SSC', 'Class: SSC'),
        'time': tr('সময়: ৩ ঘণ্টা', 'Time: 3 hours'),
        'marks': tr('পূর্ণমান: ১০০', 'Full marks: 100'),
        'date': tr('তারিখ: ', 'Date: '),
        'instructions': tr('নির্দেশনা: সব প্রশ্নের উত্তর দাও।',
            'Instructions: Answer all questions.'),
        'footer': '',
      };
  final Map<String, TextEditingController> _ctrls =
      <String, TextEditingController>{};
  final Map<String, bool> _show = <String, bool>{
    'institution': true,
    'exam': true,
    'subject': true,
    'classLine': true,
    'time': true,
    'marks': true,
    'date': false,
    'instructions': false,
    'footer': true,
  };

  @override
  void initState() {
    super.initState();
    for (final String k in _labels.keys) {
      _ctrls[k] = TextEditingController(text: _defaults[k]);
    }
    _load();
  }

  Future<void> _load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in _labels.keys) {
      final String? v = prefs.getString('examelia_header_$k');
      if (v != null && v.isNotEmpty) _ctrls[k]!.text = v;
      final bool? s = prefs.getBool('examelia_header_show_$k');
      if (s != null) _show[k] = s;
    }
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String k in _labels.keys) {
      await prefs.setString('examelia_header_$k', _ctrls[k]!.text.trim());
      await prefs.setBool('examelia_header_show_$k', _show[k]!);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Header সেভ হয়েছে', 'Header saved'))));
    }
  }

  @override
  void dispose() {
    for (final TextEditingController c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String val(String k) => _show[k]! ? _ctrls[k]!.text : '';
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: const Text('Header edit'),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              SectionTitle('Live preview'),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_show['institution']!)
                      Text(val('institution'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.black)),
                    if (_show['exam']!)
                      Text(val('exam'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Colors.black)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(val('subject'),
                            style: const TextStyle(color: Colors.black)),
                        Text(val('classLine'),
                            style: const TextStyle(color: Colors.black)),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(val('time'),
                            style: const TextStyle(color: Colors.black)),
                        Text(val('marks'),
                            style: const TextStyle(color: Colors.black)),
                      ],
                    ),
                    if (_show['date']!)
                      Text(val('date'),
                          style: const TextStyle(color: Colors.black)),
                    const Divider(color: Colors.black, thickness: 1.2),
                    if (_show['instructions']!)
                      Text(val('instructions'),
                          style: const TextStyle(
                              color: Colors.black,
                              fontStyle: FontStyle.normal)),
                  ],
                ),
              ),
              SectionTitle(tr('লাইনগুলো', 'Lines')),
              ..._labels.entries.map(
                (MapEntry<String, String> e) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _ctrls[e.key],
                          decoration: InputDecoration(labelText: e.value),
                          // নাম লিখলে পুরো screen/card rebuild নয় (hang)।
                        ),
                      ),
                      Switch(
                        value: _show[e.key]!,
                        activeThumbColor: kPrimary,
                        onChanged: (bool v) => setState(() => _show[e.key] = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: Text(tr('Header সেভ করো', 'Save header')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// প্রশ্ন খুঁজো — ক্লাস/বিভাগ/বিষয়/ধরন filter সহ সব প্রশ্নে search।
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _query = '';
  int? _classNo;
  String _division = '';
  String _subject = '';
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  final Set<String> _types = <String>{}; // খালি = সব ধরন
  int _visibleCount = 30;
  Timer? _searchTimer;
  Timer? _localSearchTimer;
  List<Question>? _cachedResults;
  String _cachedResultsSig = '';
  List<String>? _cachedSubjects;
  String _cachedSubjectsSig = '';
  bool _serverSearching = false;

  @override
  void dispose() {
    _searchTimer?.cancel();
    _localSearchTimer?.cancel();
    super.dispose();
  }

  /// Cache-এ সব প্রশ্ন থাকে না (speed fix): লেখা থামলে সার্ভারেও
  /// খুঁজে ফল cache-এ মিশিয়ে দেয়, তালিকা নিজে নিজে update হয়।
  void _scheduleServerSearch(String v) {
    _searchTimer?.cancel();
    if (v.trim().length < 2) return;
    _searchTimer = Timer(const Duration(milliseconds: 600), () async {
      if (!mounted) return;
      setState(() => _serverSearching = true);
      try {
        await AuthController.instance.searchServer(v);
      } catch (_) {}
      if (mounted) setState(() => _serverSearching = false);
    });
  }

  List<Question> get _results {
    final String sig =
        '$_query|$_classNo|$_division|$_subject|${(_types.toList()..sort()).join(',')}|${Store.instance.dataVersion.value}';
    if (_cachedResults != null && sig == _cachedResultsSig) {
      return _cachedResults!;
    }
    final List<Question> result = _computeResults();
    _cachedResults = result;
    _cachedResultsSig = sig;
    return result;
  }

  List<Question> _computeResults() {
    final String q = _query.trim().toLowerCase();
    // বিষয় বাছা থাকলে শুধু ওই বিষয় scan; ফল সর্বোচ্চ ২০০টা
    // (পুরো ৭৫ হাজারে প্রতি অক্ষরে scan নয়)।
    final Iterable<Question> base = (_subject.isNotEmpty && _classNo != null)
        ? Store.instance.questionsForSubject(_classNo!, _subject)
        : Store.instance.questions;
    final List<Question> out = <Question>[];
    for (final Question e in base) {
      if (out.length >= 200) break;
      final bool ok = () {
        if (_classNo != null && !classVisibleIn(e.classNo, _classNo!)) {
          return false;
        }
        if (_division.isNotEmpty &&
            !subjectVisibleInDivision(
                _classNo ?? e.classNo, e.subject, e.division, _division)) {
          return false;
        }
        if (_subject.isNotEmpty && e.subject != _subject) return false;
        if (_types.isNotEmpty && !_types.contains(e.type)) return false;
        if (q.isNotEmpty &&
            !containsFolded(e.stem, q) &&
            !e.options.any((String o) => containsFolded(o, q))) {
          return false;
        }
        return true;
      }();
      if (ok) out.add(e);
    }
    return out;
  }

  List<String> get _subjectOptions {
    final String sig =
        '$_classNo|$_englishVersion|${Store.instance.dataVersion.value}';
    if (_cachedSubjects != null && sig == _cachedSubjectsSig) {
      return _cachedSubjects!;
    }
    final Set<String> s = <String>{};
    for (final String key in Store.instance.groupCounts.keys
        .map(((String, bool, int, String) k) => '${k.$3}|${k.$1}')) {
      final int bar = key.indexOf('|');
      final int c = int.tryParse(key.substring(0, bar)) ?? 0;
      if (_classNo == null || classVisibleIn(c, _classNo!)) {
        s.add(key.substring(bar + 1));
      }
    }
    final List<String> result =
        subjectsForVersion(s.toList()..sort(), englishVersion: _englishVersion);
    _cachedSubjects = result;
    _cachedSubjectsSig = sig;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Store.instance.dataVersion,
      builder: (BuildContext context, int _, Widget? child) {
        final List<Question> list = _results;
        Widget chip(String label, bool on, VoidCallback tap) {
          return ChoiceChip(
            label: Text(label),
            selected: on,
            selectedColor: kPrimary,
            labelStyle: TextStyle(color: on ? kOnPrimary : kPrimary),
            backgroundColor: kSurface,
            side: BorderSide(color: kBorder),
            onSelected: (_) => setState(tap),
          );
        }

        return Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
              leading: exameliaBackButton(context),
              title: Text(tr('প্রশ্ন খুঁজো', 'Search questions')),
              actions: <Widget>[fontSizeTopButton()]),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: tr('প্রশ্নের লেখা দিয়ে খুঁজো…',
                            'Search by question text…'),
                        prefixIcon: Icon(Icons.search, color: kMuted),
                      ),
                      onChanged: (String v) {
                        // প্রতি অক্ষরে পুরো bank scan নয়: লেখা
                        // থামলে ৩০০ms পর একবার খুঁজবে।
                        _localSearchTimer?.cancel();
                        _localSearchTimer =
                            Timer(const Duration(milliseconds: 300), () {
                          if (!mounted) return;
                          setState(() {
                            _query = v;
                            _visibleCount = 30;
                          });
                        });
                        _scheduleServerSearch(v);
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          chip(tr('সব ক্লাস', 'All classes'), _classNo == null,
                              () => _classNo = null),
                          for (final int c in classOptions)
                            chip(classShortLabel(c), _classNo == c, () {
                              _classNo = c;
                              _subject = '';
                            }),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          chip(tr('সব বিভাগ', 'All divisions'),
                              _division.isEmpty, () => _division = ''),
                          ...divisions.map((String d) => chip(divisionLabel(d),
                              _division == d, () => _division = d)),
                          chip(tr('সব ধরন', 'All types'), _types.isEmpty,
                              () => _types.clear()),
                          ...questionTypes.entries.map(
                              (MapEntry<String, String> e) => chip(
                                  typeLabel(e.key),
                                  _types.contains(e.key),
                                  () => _types.contains(e.key)
                                      ? _types.remove(e.key)
                                      : _types.add(e.key))),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: VersionMenu(
                      englishVersion: _englishVersion,
                      onChanged: (bool v) => setState(() {
                        _englishVersion = v;
                        _subject = '';
                        _visibleCount = 30;
                      }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey<String>('search-subject-$_subject'),
                      initialValue: _subject,
                      decoration:
                          InputDecoration(labelText: tr('বিষয়', 'Subject')),
                      items: <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                            value: '',
                            child: Text(tr('সব বিষয়', 'All subjects'))),
                        ..._subjectOptions.map((String s) =>
                            DropdownMenuItem<String>(value: s, child: Text(s))),
                      ],
                      onChanged: (String? v) =>
                          setState(() => _subject = v ?? ''),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                          tr('মোট ${numStr(list.length)}টি প্রশ্ন পাওয়া গেছে',
                                  'Found ${numStr(list.length)} questions in total') +
                              (_serverSearching
                                  ? tr(' · সার্ভারে খুঁজছে…',
                                      ' · searching server…')
                                  : ''),
                          style: TextStyle(color: kMuted)),
                    ),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? Center(
                            child: Text(
                                tr('কোনো প্রশ্ন পাওয়া যায়নি',
                                    'No questions found'),
                                style: TextStyle(color: kMuted)))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                            itemCount: (_visibleCount < list.length
                                    ? _visibleCount
                                    : list.length) +
                                (_visibleCount < list.length ? 1 : 0),
                            itemBuilder: (BuildContext context, int i) {
                              if (i >= _visibleCount) {
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        setState(() => _visibleCount += 30),
                                    icon: const Icon(Icons.expand_more),
                                    label: Text(tr(
                                        'আরো প্রশ্ন দেখাও (${numStr(list.length - _visibleCount)}টি বাকি)',
                                        'Show more (${list.length - _visibleCount} left)')),
                                  ),
                                );
                              }
                              return RepaintBoundary(
                                key: ValueKey<String>(list[i].id),
                                child: QuestionCard(
                                    question: list[i],
                                    number: i + 1,
                                    selectable: true),
                              );
                            },
                          ),
                  ),
                  ValueListenableBuilder<int>(
                    valueListenable: Store.instance.selectionVersion,
                    builder: (BuildContext context, int _, Widget? child) {
                      final int selectedCount = Store.instance
                          .selectedIdsForScopeKey(
                              Store.instance.activeSelectionScope())
                          .length;
                      if (selectedCount == 0) {
                        return const SizedBox.shrink();
                      }
                      return Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: kPrimary,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                tr('${numStr(selectedCount)}টি সিলেক্ট করা',
                                    '${numStr(selectedCount)} selected'),
                                style: TextStyle(
                                    color: kOnPrimary,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kAmber,
                                foregroundColor: kOnPrimary,
                                minimumSize: const Size(0, 44),
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) => const SortScreen()),
                                );
                              },
                              child:
                                  Text(tr('সেট তৈরি করুন →', 'Create set →')),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Auto প্রশ্নের source বাছাই (akter, ২০২৬-১২-২১): generate-এর আগেই
/// কোন source থেকে প্রশ্ন বানাবে তা বাছা যাবে, একাধিকও একসঙ্গে।
/// '' = সব source,
/// 'school_college' = স্কুল + কলেজ দুটোই। বাকিগুলো হুবহু ওই source-ই।
const List<(String, String, String)> autoSourceOptions =
    <(String, String, String)>[
  ('', 'সব source', 'All sources'),
  ('board', 'বোর্ড প্রশ্ন', 'Board'),
  ('textbook', 'টেক্সটবুক প্রশ্ন', 'Textbook'),
  ('school_college', 'স্কুল/কলেজ প্রশ্ন', 'School/College'),
  ('extra', 'এক্সট্রা প্রশ্ন', 'Extra'),
];

/// একাধিক source একসঙ্গে বাছা (akter, ২০২৬-১২-২১): খালি set
/// বা '' থাকলে সব source; নাহলে বাছা sourceগুলোর যেকোনো একটা
/// মিললেই প্রশ্ন আসবে (যেমন Board + Textbook একসঙ্গে)।
bool autoSourcesMatch(Set<String> selected, String questionSource) {
  if (selected.isEmpty || selected.contains('')) return true;
  return selected.any((String v) => autoSourceMatches(v, questionSource));
}

/// Source chip toggle: 'সব source' চাপলে বাকি সব বাদ; অন্য chip
/// চাপলে 'সব' বাদ গিয়ে ওটা যোগ/বাদ হয়; সব বাদ গেলে আবার 'সব'।
Set<String> toggleAutoSource(Set<String> current, String value) {
  if (value.isEmpty) return <String>{''};
  final Set<String> next = Set<String>.of(current)..remove('');
  if (!next.remove(value)) next.add(value);
  return next.isEmpty ? <String>{''} : next;
}

bool autoSourceMatches(String selected, String questionSource) {
  if (selected.isEmpty) return true;
  if (selected == 'school_college') {
    return questionSource == 'school' || questionSource == 'college';
  }
  if (selected == 'textbook') {
    // বইয়ের প্রশ্ন নানা নামে থাকে: textbook / অক্ষরপত্র /
    // মাহবুবুর রহমান / general — সবই টেক্সটবুক group।
    return questionSource == 'textbook' ||
        questionSource == 'book' ||
        questionSource == 'akkharpatra' ||
        questionSource == 'mahbub' ||
        questionSource == 'general';
  }
  return questionSource == selected;
}

/// বাছা source group-কে server query-র আসল source মানে ভাঙা:
/// 'school_college' database-এ কোনো source নয় (school/college
/// আলাদা), 'textbook' group-এর প্রশ্ন book/akkharpatra/
/// mahbub/general নামেও থাকে। আগে group নামটাই server-এ
/// যেত বলে স্কুল/কলেজ বাছলে server থেকে ০ প্রশ্ন আসত, শুধু
/// download করা pool-ই চলত (ANR/source audit ২০২৬-১২-২৩)।
/// '' (সব) থাকলে আগের মতোই {''} — default source server-এ।
Set<String> expandSourcesForServer(Set<String> selected) {
  if (selected.isEmpty || selected.contains('')) return <String>{''};
  final Set<String> out = <String>{};
  for (final String v in selected) {
    switch (v) {
      case 'school_college':
        out.addAll(const <String>['school', 'college']);
      case 'textbook':
        out.addAll(const <String>[
          'textbook',
          'book',
          'akkharpatra',
          'mahbub',
          'general',
        ]);
      default:
        out.add(v);
    }
  }
  return out;
}

/// Self Test-এ শুধু MCQ আর সংক্ষিপ্ত (Short) — সৃজনশীল/CQ
/// Self Test থেকে পুরোপুরি বাদ (akter, ২০২৬-১২-২৩):
/// setup-এর ধরন বাছাই, load আর পরীক্ষা — কোথাও CQ নয়।
/// '' = MCQ + Short দুটোই।
const List<String> selfTestTypes = <String>['mcq', 'short'];

bool selfTestTypeAllowed(String type) => selfTestTypes.contains(type);

/// Self Test-এর default সময়: MCQ-ও ১ মিনিট/প্রশ্ন, Short-ও
/// ১ মিনিট/প্রশ্ন (akter, ২০২৬-১২-২৩; ৫০ প্রশ্ন = ৫০ মিনিট)।
/// User নিজে সময় বদলালে সেটাই থাকবে — count বদলালে manual
/// সময় overwrite হবে না (setup-এ _minutesManual flag)।
int selfTestDefaultMinutes(int count) => count.clamp(1, 300);

/// খোঁজা: query-তে ইংরেজি অক্ষর না থাকলে (বাংলা/সংখ্যা)
/// stem-এর পুরো copy lowercase না করেই সরাসরি মিল —
/// প্রতি প্রশ্নে toLowerCase() allocation-ই বড় subject/all
/// search-এ UI আটকাত (ANR audit ২০২৬-১২-২৩)।
/// [needleLower] আগেই lowercase করা query।
bool containsFolded(String haystack, String needleLower) {
  if (needleLower.isEmpty) return true;
  bool hasLatin = false;
  for (final int u in needleLower.codeUnits) {
    if (u >= 0x61 && u <= 0x7A) {
      hasLatin = true;
      break;
    }
  }
  return hasLatin
      ? haystack.toLowerCase().contains(needleLower)
      : haystack.contains(needleLower);
}

/// ক্লাস অনুযায়ী Auto source chip: ক্লাস ১-৮-এ School/College
/// chip disabled (ধূসর, select নয় — akter, ২০২৬-১২-২৫);
/// English 1st (SSC/HSC/Admission)-এ Textbook chip-ই নেই।
List<(String, String, String)> autoSourceOptionsFor(int classNo,
    {String subject = ''}) {
  final bool noTextbook = isEnglishFirstPaperSubject(classNo, subject);
  if (classNo <= 8) {
    return const <(String, String, String)>[
      ('', 'সব source', 'All sources'),
      ('textbook', 'টেক্সটবুক প্রশ্ন', 'Textbook'),
      ('school_college', 'স্কুল/কলেজ প্রশ্ন', 'School/College'),
      ('extra', 'এক্সট্রা প্রশ্ন', 'Extra'),
    ];
  }
  if (classNo == 13) {
    return <(String, String, String)>[
      ('', 'সব source', 'All sources'),
      if (!noTextbook) ('textbook', 'সাধারণ প্রশ্ন', 'General'),
      ('extra', 'এক্সট্রা প্রশ্ন', 'Extra'),
    ];
  }
  if (noTextbook) {
    return autoSourceOptions
        .where(((String, String, String) o) => o.$1 != 'textbook')
        .toList();
  }
  return autoSourceOptions;
}

/// Auto/Self source chip disabled কিনা: ক্লাস ১-৮-এ
/// School/College select করা যাবে না।
bool autoSourceChipDisabled(int classNo, String value) =>
    classNo <= 8 && value == 'school_college';

/// Dropdown-এর নিরাপদ value: value তালিকায় না থাকলে প্রথমটা,
/// তালিকা ফাঁকা হলে null। আগে ফাঁকা তালিকায় _subject value
/// দিয়ে Dropdown বানালে Flutter assertion-এ app crash করত
/// (akter, ২০২৬-১২-২২)।
String? safeDropdownValue(String value, List<String> items) {
  if (items.isEmpty) return null;
  return items.contains(value) ? value : items.first;
}

/// Auto বাছাই: এক pass-এ reservoir sampling, ধরন ধরে সংখ্যা,
/// একই লেখা (stem) দুইবার নয়। Pool যত বড়ই হোক (HM2 ~৯
/// হাজার) শুধু দরকারি কয়টাই থাকে, পুরো pool copy/shuffle নয়।
/// count pool-এর চেয়ে বেশি চাইলে যা আছে তাই আসে, crash নয়।
List<Question> autoPickQuestions({
  required List<Question> pool,
  required Map<String, int> counts,
  required bool Function(Question) accept,
  Random? random,
}) {
  final Random rnd = random ?? Random();
  final Map<String, List<Question>> picked = <String, List<Question>>{
    for (final String t in counts.keys) t: <Question>[],
  };
  final Map<String, int> seen = <String, int>{};
  final Set<String> seenIds = <String>{};
  for (final Question q in pool) {
    final int want = counts[q.type] ?? 0;
    if (want <= 0 || !seenIds.add(q.id)) continue;
    if (!accept(q)) continue;
    final int n = (seen[q.type] ?? 0) + 1;
    seen[q.type] = n;
    final List<Question> bucket = picked[q.type]!;
    if (bucket.length < want) {
      bucket.add(q);
    } else {
      final int j = rnd.nextInt(n);
      if (j < want) bucket[j] = q;
    }
  }
  final Set<String> stems = <String>{};
  final List<Question> out = <Question>[
    for (final String t in counts.keys)
      ...picked[t]!
          .where((Question q) => stems.add(q.stem.trim().toLowerCase())),
  ];
  // উদ্দীপক group ভাঙা যাবে না (akter, ২০২৬-১২-২৫): বাছাইয়ে
  // এক সদস্য এলে pool থেকে বাকি সদস্যও একসঙ্গে আসবে
  // (সংখ্যা সর্বোচ্চ ২টা বাড়তে পারে), ক্রম group অনুযায়ী।
  final List<Object> poolItems = groupStimulusItems(
      pool.where((Question q) => q.type == 'mcq' && accept(q)).toList());
  final List<Question> expanded = <Question>[];
  final Set<String> added = <String>{};
  for (final Question q in out) {
    if (!added.add(q.id)) continue;
    StimulusMcqGroup? group;
    for (final Object item in poolItems) {
      if (item is StimulusMcqGroup &&
          item.questions.any((Question gq) => gq.id == q.id)) {
        group = item;
        break;
      }
    }
    if (group == null) {
      expanded.add(q);
    } else {
      for (final Question gq in group.questions) {
        if (added.add(gq.id)) expanded.add(gq);
      }
    }
  }
  return expanded;
}

/// Full Standard Question (akter, 2026-12-26 live test):
/// Auto-তে শুধু MCQ/CQ/Short count দিলে English paper
/// sample/marks অনুযায়ী হতো না — passage আসত না, Q-slot
/// order/marks মিলত না। SSC/HSC English 1st/2nd-এ এখন
/// Marks Distribution-এর প্রতিটি Q-slot ধরে একটা করে
/// পূর্ণ ১০০ নম্বরের standard প্রশ্ন বানানো যায়। কোনো
/// slot-এর প্রশ্ন database/pack-এ না থাকলে সেটা লুকানো
/// নয় — missing বলে দেখানো হয়, ভুয়া full দাবি নয়।
typedef StandardEnglishSlot = ({
  String q,
  String label,
  int marks,
  String chapter,
  List<String> keywords,
  int count,
  int answerCount,
  String passageKind,
  String passageSection,
  String instruction,
  String section,
  bool wholeTable,
});

@visibleForTesting
bool isStandardEnglishAuto(int classNo, String subject) {
  final int c = normalizeClassNo(classNo);
  return (c >= 6 && c <= 8 || c == 9 || c == 11) &&
      (isEnglishFirstPaperName(c, subject) ||
          isEnglishSecondPaperName(c, subject));
}

/// Root slot model (data.dart englishPatternSlots) থেকেই —
/// আলাদা তালিকা নয়, তাই count/marks/section drift হয় না।
/// Poem/Story count 8 (any 5), Information Transfer whole
/// table count 1, বাকি পুরো প্রশ্ন count 1।
@visibleForTesting
List<StandardEnglishSlot> standardEnglishSlots(int classNo, String subject) {
  if (!isStandardEnglishAuto(classNo, subject)) {
    return const <StandardEnglishSlot>[];
  }
  return <StandardEnglishSlot>[
    for (final EnglishPatternSlot s in englishPatternSlots(classNo, subject))
      (
        q: s.q,
        label: s.label,
        marks: s.marks.round(),
        chapter: s.chapter,
        keywords: s.keywords,
        count: s.count,
        answerCount: s.effectiveAnswerCount,
        passageKind: s.passageKind,
        passageSection: s.passageSection,
        instruction: s.instruction,
        section: s.section,
        wholeTable: s.wholeTable,
      ),
  ];
}

/// Auto slot count বাছাই (akter, 2026-12-28): প্রতিটি Q-slot-এ
/// stepper-এ কম/বেশি, 0 দিলে slot বাদ — marks সেই অনুযায়ী।
/// Poem/Story any-five: answerCount পর্যন্ত marks আনুপাতিক,
/// count-এর বেশি নিলে প্রতি বাড়তি item-এ per-item marks।
@visibleForTesting
StandardEnglishSlot standardSlotWithCount(StandardEnglishSlot slot, int n) {
  if (n <= 0) {
    return (
      q: slot.q,
      label: slot.label,
      marks: 0,
      chapter: slot.chapter,
      keywords: slot.keywords,
      count: 0,
      answerCount: 0,
      passageKind: slot.passageKind,
      passageSection: slot.passageSection,
      instruction: slot.instruction,
      section: slot.section,
      wholeTable: slot.wholeTable
    );
  }
  final int ans = n < slot.answerCount
      ? n
      : slot.answerCount + (n > slot.count ? n - slot.count : 0);
  final double marks = n <= slot.answerCount
      ? slot.marks * n / slot.answerCount
      : slot.marks +
          (n > slot.count
              ? slot.marks / slot.answerCount * (n - slot.count)
              : 0);
  return (
    q: slot.q,
    label: slot.label,
    marks: marks.round(),
    chapter: slot.chapter,
    keywords: slot.keywords,
    count: n,
    answerCount: ans,
    passageKind: slot.passageKind,
    passageSection: slot.passageSection,
    instruction: slot.instruction,
    section: slot.section,
    wholeTable: slot.wholeTable
  );
}

@visibleForTesting
String standardSlotKey(StandardEnglishSlot slot) => '${slot.q}|${slot.label}';

/// Standard Auto root pick (2026-12-28-bx): pool থেকে
/// প্রতিটি pattern slot-এ ঠিক count-টা valid item, exact
/// slot match ছাড়া নয় (keyword fallback-এ অন্য slot-এর
/// প্রশ্ন ঢুকে duplicate/order/total ভাঙত)। একই id/stem
/// দুই slot-এ নয়, candidate মাঝখান থেকে (প্রথম page
/// bias নয়), ফল board order-এ। existing থাকলে শুধু
/// ঘাটতি slot ভরে (+Auto), পূর্ণ slot ছোঁয় না।
@visibleForTesting
({List<Question> picked, List<String> missing}) standardAutoPick({
  required List<Question> pool,
  required int classNo,
  required String subject,
  List<Question> existing = const <Question>[],
  Map<String, int> wantedCounts = const <String, int>{},
  bool Function(Question)? accept,
}) {
  final List<EnglishPatternSlot> slots = englishPatternSlots(classNo, subject);
  final Set<String> usedIds = existing.map((Question q) => q.id).toSet();
  String stemKey(Question q) =>
      q.stem.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final Set<String> usedStems = existing.map(stemKey).toSet();
  final Map<String, int> have = <String, int>{};
  for (final Question q in existing) {
    if (q.type == 'passage') continue;
    final EnglishPatternSlot? slot = englishPatternSlotFor(
        classNo: classNo, subject: subject, chapter: q.chapter, stem: q.stem);
    if (slot != null) have[slot.key] = (have[slot.key] ?? 0) + 1;
  }
  final Map<String, List<Question>> bySlot = <String, List<Question>>{};
  for (final Question q in pool) {
    if (q.type == 'passage' || q.stem.trim().isEmpty) continue;
    if (accept != null && !accept(q)) continue;
    final EnglishPatternSlot? slot = englishPatternSlotFor(
        classNo: classNo, subject: subject, chapter: q.chapter, stem: q.stem);
    if (slot == null) continue;
    bySlot.putIfAbsent(slot.key, () => <Question>[]).add(q);
  }
  final List<Question> picked = <Question>[];
  final List<String> missing = <String>[];
  for (final EnglishPatternSlot slot in slots) {
    int need = (wantedCounts[slot.key] ?? slot.count) - (have[slot.key] ?? 0);
    if (need <= 0) continue;
    final List<Question> cands = <Question>[...?bySlot[slot.key]]
      ..sort((Question a, Question b) => a.id.compareTo(b.id));
    // মাঝখান থেকে শুরু, তারপর দুই দিকে — প্রথম item bias নয়।
    final List<Question> ordered = <Question>[];
    if (cands.isNotEmpty) {
      final int mid = cands.length ~/ 2;
      for (int d = 0; ordered.length < cands.length; d++) {
        if (mid + d < cands.length) ordered.add(cands[mid + d]);
        if (d > 0 && mid - d >= 0) ordered.add(cands[mid - d]);
      }
    }
    final Set<String> sourceSeen = <String>{};
    for (final int pass in <int>[0, 1]) {
      for (final Question q in ordered) {
        if (need <= 0) break;
        if (usedIds.contains(q.id) || usedStems.contains(stemKey(q))) {
          continue;
        }
        // Poems/Stories: আলাদা poem/story থেকে।
        final String src = RegExp(r'"([^"]{3,})"')
                .firstMatch(q.stem)
                ?.group(1)
                ?.toLowerCase() ??
            '';
        if (pass == 0 &&
            (slot.label.contains('Poem') || slot.label.contains('Stories')) &&
            src.isNotEmpty &&
            sourceSeen.contains(src)) {
          continue;
        }
        if (src.isNotEmpty) sourceSeen.add(src);
        usedIds.add(q.id);
        usedStems.add(stemKey(q));
        picked.add(q.copyWith(chapter: '${slot.q} · ${slot.label}'));
        need--;
      }
    }
    if (need > 0) missing.add('${slot.q} ${slot.label}');
  }
  return (picked: picked, missing: missing);
}

/// Board order sort: slot ক্রম, slot-হীন শেষে আগের ক্রমে।
@visibleForTesting
List<Question> sortEnglishBoardOrder(
    List<Question> qs, int classNo, String subject) {
  final List<EnglishPatternSlot> slots = englishPatternSlots(classNo, subject);
  int rank(Question q) {
    if (q.type == 'passage') {
      // Passage তার প্রথম প্রশ্নের slot-এর আগে।
      for (final Question r in qs) {
        if (r.passageId == q.id && r.type != 'passage') {
          final EnglishPatternSlot? s = englishPatternSlotFor(
              classNo: classNo,
              subject: subject,
              chapter: r.chapter,
              stem: r.stem);
          if (s != null)
            return slots.indexWhere((e) => e.key == s.key) * 100 - 1;
        }
      }
      return -1;
    }
    final EnglishPatternSlot? s = englishPatternSlotFor(
        classNo: classNo, subject: subject, chapter: q.chapter, stem: q.stem);
    if (s == null) return 1 << 20;
    return slots.indexWhere((e) => e.key == s.key) * 100;
  }

  final List<(int, int, Question)> tagged = <(int, int, Question)>[
    for (int i = 0; i < qs.length; i++) (rank(qs[i]), i, qs[i]),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return tagged.map((e) => e.$3).toList();
}

/// Auto প্রশ্ন — ধরন অনুযায়ী সংখ্যা দিলে এলোমেলো প্রশ্নে সেট বানায়।
class AutoQuestionScreen extends StatefulWidget {
  const AutoQuestionScreen({super.key, this.pickForExam = false});

  /// Live Exam থেকে এলে: বানানো প্রশ্ন সেট সেভ না করে
  /// "পরীক্ষায় যোগ করো" চাপলে প্রশ্নগুলো ফেরত যায়।
  final bool pickForExam;
  @override
  State<AutoQuestionScreen> createState() => _AutoQuestionScreenState();
}

class _AutoQuestionScreenState extends State<AutoQuestionScreen> {
  int _classNo = 9;
  String _division = divisions.first;
  String _subject = 'গণিত';
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  String _chapter = '';
  String _subChapter = '';
  Set<String> _sources = <String>{''};
  final Map<String, int> _counts = <String, int>{
    'mcq': 10,
    'cq': 2,
    'short': 5,
  };
  List<Question> _generated = <Question>[];
  bool _generating = false;
  int _showCount = 15;
  String _subsKey = '';
  List<String> _subsCache = <String>[];
  String _chapsKey = '';
  List<String> _chapsCache = <String>[];
  final TextEditingController _name = TextEditingController();
  int _genToken = 0;
  // শেষ generate-এর pool (database + cache): বদলি (swap) এখান
  // থেকেই হবে, cache-এ merge করা হয় না বলে।
  List<Question> _lastPool = <Question>[];
  String _poolSig = '';
  Map<String, int> _poolCounts = <String, int>{};

  bool _standard = false;
  final Map<String, int> _slotCounts = <String, int>{};
  List<String> _standardMissing = <String>[];
  int _standardMarks = 0;
  String _standardProgress = '';

  Question _slotQuestion(Question q, StandardEnglishSlot slot,
      {required bool first, String stem = ''}) {
    // Stem-এ instruction/passage নয়: heading root slot থেকে,
    // passage আলাদা block একবার (akter, build 173)।
    String body = normalizeEnglishStem(stem.isEmpty ? q.stem : stem,
        subject: q.subject, chapter: slot.chapter);
    final QuestionInstruction? split = splitQuestionInstruction(body);
    if (split != null &&
        (slot.instruction.isEmpty ||
            split.instruction.toLowerCase().contains(
                slot.instruction.split(' ').take(3).join(' ').toLowerCase()) ||
            // Q3 variant ('Fill in the gaps with the correct
            // form…') canonical 'Read the text…' দিয়ে শুরু
            // নয়, তবু heading-এর সঙ্গে duplicate নয়।
            (slot.label.toLowerCase().contains('right form') &&
                (split.instruction.toLowerCase().contains('right form') ||
                    split.instruction
                        .toLowerCase()
                        .contains('correct form of verb'))))) {
      body = split.body;
    }
    return Question(
      id: q.id,
      classNo: q.classNo,
      division: q.division,
      subject: q.subject,
      chapter: '${slot.q} · ${slot.label}',
      source: q.source,
      type: q.type,
      stem: body,
      options: q.options,
      board: q.board,
      year: q.year,
      institution: q.institution,
      answer: q.answer,
      explanation: q.explanation,
      sourceLabel: q.sourceLabel,
      subChapter: q.subChapter,
      passageId: q.passageId,
    );
  }

  Future<List<Map<dynamic, dynamic>>> _loadStandardPassages(
      int classNo, String subject) async {
    final String path = passagePackPath(classNo, subject);
    final String dest = 'passage_${path.replaceAll('/', '_')}';
    String? json;
    try {
      json = await AuthController.instance
          .readDownloadedPackFile(dest)
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (json == null || json.isEmpty) {
      final http.Response r = await http.get(
        Uri.parse('$kSupabaseUrl/storage/v1/object/public/'
            'examelia-formulas/$path?v=${DateTime.now().millisecondsSinceEpoch}'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 30));
      if (r.statusCode != 200 || r.body.isEmpty) return const [];
      json = r.body;
      unawaited(() async {
        try {
          if (packFilesSupported) await writePackFileAtomic(dest, json!);
        } catch (_) {}
      }());
    }
    try {
      return await compute(parsePassagesJson, json);
    } catch (_) {
      return parsePassagesJson(json);
    }
  }

  bool _passageSourceOk(Map<dynamic, dynamic> p, Set<String> sources) {
    if (sources.isEmpty || sources.contains('')) return true;
    final String src = _pStr(p, <String>['source']).toLowerCase();
    if (src.isNotEmpty && autoSourcesMatch(sources, src)) return true;
    // Board label থাকলে board source হিসেবে ধরা যায়।
    if (sources.contains('board') && _pStr(p, <String>['board']).isNotEmpty) {
      return true;
    }
    return src.isEmpty && sources.contains('textbook');
  }

  List<Question> _standardPassageQuestions({
    required List<Map<dynamic, dynamic>> passages,
    required List<StandardEnglishSlot> slots,
    required int classNo,
    required String subject,
    required Set<String> sources,
    required List<String> missing,
    required Random rnd,
  }) {
    final Map<String, List<StandardEnglishSlot>> byKind =
        <String, List<StandardEnglishSlot>>{};
    for (final StandardEnglishSlot s in slots) {
      byKind.putIfAbsent(s.passageKind, () => <StandardEnglishSlot>[]).add(s);
    }
    final List<Question> out = <Question>[];
    byKind.forEach((String kind, List<StandardEnglishSlot> kindSlots) {
      final List<Map<dynamic, dynamic>> candidates = passages
          .where((Map<dynamic, dynamic> p) =>
              _pStr(p, <String>['kind']).toLowerCase() == kind &&
              _passageSourceOk(p, sources))
          .toList()
        ..shuffle(rnd);
      Map<dynamic, dynamic>? best;
      int bestScore = -1;
      for (final Map<dynamic, dynamic> p in candidates) {
        int score = 0;
        for (final StandardEnglishSlot s in kindSlots) {
          final int n = passageQuestionsOf(p)
              .where((Map<dynamic, dynamic> q) =>
                  _pStr(q, <String>['section', 'questionNo'])
                      .toUpperCase()
                      .replaceAll(RegExp(r'[\s.]'), '') ==
                  s.passageSection)
              .length;
          score += n >= s.count ? s.count * 10 : n;
        }
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
      if (best == null) {
        for (final StandardEnglishSlot s in kindSlots) {
          missing.add('${s.q} ${s.label}');
        }
        return;
      }
      final Map<dynamic, dynamic> passage = best;
      final String text =
          _pStr(passage, <String>['passage', 'text', 'content']);
      final List<Map<dynamic, dynamic>> all = passageQuestionsOf(passage);
      // Passage একবার, block হিসেবে — প্রতি প্রশ্নে নয়।
      out.add(_passageBlockQuestion(passage, classNo, subject));
      for (final StandardEnglishSlot s in kindSlots) {
        if (s.wholeTable) {
          final List<Map<dynamic, dynamic>> rows = all
              .where((Map<dynamic, dynamic> q) =>
                  _pStr(q, <String>['section', 'questionNo'])
                      .toUpperCase()
                      .replaceAll(RegExp(r'[\s.]'), '') ==
                  s.passageSection)
              .toList();
          if (rows.isEmpty) {
            missing.add('${s.q} ${s.label} (0/1)');
          } else {
            out.add(_slotQuestion(
                s.label.contains('Information')
                    ? informationTransferWholeQuestion(
                        passage, classNo, subject)
                    : _passageQuestion(
                        rows.first, passage, classNo, subject, text, 0),
                s,
                first: true));
          }
          continue;
        }
        int subRank(Map<dynamic, dynamic> q) {
          final String t = '${_pStr(q, <String>[
                'sub',
                'label'
              ])} ${_pStr(q, <String>['stem', 'question'])}';
          final RegExpMatch? m =
              RegExp(r'\(([a-j])\)').firstMatch(t.toLowerCase());
          return m == null ? 99 : m.group(1)!.codeUnitAt(0);
        }

        final List<Map<dynamic, dynamic>> qs = all
            .where((Map<dynamic, dynamic> q) =>
                _pStr(q, <String>['section', 'questionNo'])
                    .toUpperCase()
                    .replaceAll(RegExp(r'[\s.]'), '') ==
                s.passageSection)
            .toList()
          ..sort((a, b) => subRank(a).compareTo(subRank(b)));
        if (qs.length > s.count) qs.removeRange(s.count, qs.length);
        // এক passage-এ slot ঘাটতি (C6 Q1/Q3/Q4, C7 Q4):
        // একই kind-এর অন্য passage থেকে পূরণ, block-সহ।
        if (qs.length < s.count) {
          for (final Map<dynamic, dynamic> other in candidates) {
            if (qs.length >= s.count) break;
            if (identical(other, passage)) continue;
            final List<Map<dynamic, dynamic>> extra = passageQuestionsOf(other)
                .where((Map<dynamic, dynamic> q) =>
                    _pStr(q, <String>['section', 'questionNo'])
                        .toUpperCase()
                        .replaceAll(RegExp(r'[\s.]'), '') ==
                    s.passageSection)
                .toList()
              ..sort((a, b) => subRank(a).compareTo(subRank(b)));
            if (extra.isEmpty) continue;
            out.add(_passageBlockQuestion(other, classNo, subject));
            for (final Map<dynamic, dynamic> q in extra) {
              if (qs.length >= s.count) break;
              qs.add(<dynamic, dynamic>{
                ...q,
                '_passage': other,
              });
            }
          }
        }
        if (qs.length < s.count) {
          missing.add('${s.q} ${s.label} (${qs.length}/${s.count})');
        }
        for (int i = 0; i < qs.length; i++) {
          final Map<dynamic, dynamic> q = qs[i];
          final dynamic rawOptions = q['options'];
          final List<String> options = rawOptions is List
              ? rawOptions.map((dynamic e) => e.toString()).toList()
              : <String>[];
          final String stem = _pStr(q, <String>['stem', 'question']);
          final Question base = Question(
            id: passageQuestionIdFor(
                q,
                classNo,
                _pStr((q['_passage'] as Map<dynamic, dynamic>?) ?? passage,
                    <String>['passage', 'text', 'content']),
                all.indexOf(q)),
            classNo: classNo,
            division: '',
            subject: subject,
            chapter: s.label,
            source: _pStr(q, <String>['source']).isEmpty
                ? 'textbook'
                : _pStr(q, <String>['source']),
            type: _pStr(q, <String>['type']).isEmpty
                ? (options.isNotEmpty ? 'mcq' : 'short')
                : _pStr(q, <String>['type']),
            stem: stem,
            options: options,
            board: _pStr(q, <String>['board']).isEmpty
                ? _pStr(passage, <String>['board'])
                : _pStr(q, <String>['board']),
            year: _pStr(q, <String>['year']).isEmpty
                ? _pStr(passage, <String>['year'])
                : _pStr(q, <String>['year']),
            institution: _pStr(q, <String>['institution', 'school', 'college']),
            answer: _pStr(q, <String>['answer']),
            explanation: _pStr(q, <String>['explanation']),
            sourceLabel: _pStr(q, <String>['sourceLabel', 'source_label']),
            passageId: passageBlockIdFor(
                (q['_passage'] as Map<dynamic, dynamic>?) ?? passage, classNo),
          );
          out.add(_slotQuestion(base, s, first: i == 0));
        }
      }
    });
    return out;
  }

  Future<List<Question>> _standardDatabaseSlot({
    required StandardEnglishSlot slot,
    required int classNo,
    required String division,
    required String subject,
    required Set<String> sources,
    required Random rnd,
  }) async {
    bool accept(Question q) =>
        questionMatchesSubject(q, classNo, subject) &&
        autoSourcesMatch(sources, q.source) &&
        (classNo <= 8 ||
            subjectVisibleInDivision(
                classNo, q.subject, q.division, division)) &&
        (englishPatternSlotFor(
                        classNo: classNo,
                        subject: subject,
                        chapter: q.chapter,
                        stem: q.stem)
                    ?.key ==
                '${slot.q}|${slot.label}' ||
            // Passage slot DB supplement (C6-8): stored chapter
            // নাম slot label নয়, stem/type আকারে চেনা।
            (slot.passageKind.isNotEmpty &&
                ((slot.label.contains('MCQ') && q.options.length >= 3) ||
                    (slot.label.contains('Vocabulary') &&
                        RegExp(r'synonym|antonym', caseSensitive: false)
                            .hasMatch(q.stem)) ||
                    (slot.label.contains('True/False') &&
                        RegExp(r'true|false', caseSensitive: false)
                            .hasMatch(q.stem)) ||
                    (slot.label.contains('Gap') && q.stem.contains('___')))));
    final Map<String, Question> byId = <String, Question>{};
    void addAll(Iterable<Question> qs) {
      for (final Question q in qs) {
        if (accept(q)) byId[q.id] = q;
      }
    }

    final List<String> available =
        Store.instance.chaptersWithRemote(subject, classNo);
    final String resolved = resolveEnglishTopicChapter(
        EnglishTopic(slot.label,
            chapter: slot.chapter, keywords: slot.keywords),
        available);
    // Local cache আগে (offline-এও চলবে), তারপর server page।
    addAll(Store.instance.questionsForSubject(classNo, subject).where(
        (Question q) =>
            chapterMatches(q.chapter, resolved) ||
            slot.keywords
                .any((String k) => q.chapter.toLowerCase().contains(k))));
    final Set<String> serverSources = sources.contains('')
        ? sourcesForSubject(classNo, subject).toSet()
        : expandSourcesForServer(sources);
    try {
      Future<QuestionPageResult> page(int pg, {String search = ''}) =>
          AuthController.instance.fetchQuestionPage(
            classNo: classNo,
            division: division,
            subject: subject,
            chapter: search.isEmpty ? resolved : '',
            sources: serverSources,
            type: '',
            boards: const <String>{},
            year: '',
            search: search,
            page: pg,
          );
      final QuestionPageResult first = await page(1);
      addAll(first.questions);
      final int pages =
          (first.total + kQuestionsPerPage - 1) ~/ kQuestionsPerPage;
      if (pages > 1) {
        // মাঝের page (প্রথম page bias নয়) + শেষ page।
        final int mid = (pages ~/ 2) + 1;
        if (mid != 1) addAll((await page(mid)).questions);
        if (pages != mid && pages != 1) {
          addAll((await page(pages)).questions);
        }
      }
      if (byId.isEmpty) {
        // Chapter নামের variant ধরে আবার (Matching /
        // Matching (Q.6) / Rearranging Sentences…)।
        for (final String variant in <String>{
          slot.chapter,
          slot.label,
          ...slot.keywords,
        }) {
          if (variant.isEmpty || variant == resolved) continue;
          final QuestionPageResult r =
              await AuthController.instance.fetchQuestionPage(
            classNo: classNo,
            division: division,
            subject: subject,
            chapter: variant,
            sources: serverSources,
            type: '',
            boards: const <String>{},
            year: '',
            search: '',
            page: 1,
          );
          addAll(r.questions);
          if (byId.isNotEmpty) break;
        }
      }
      if (byId.isEmpty && slot.keywords.isNotEmpty) {
        addAll((await page(1, search: slot.keywords.first)).questions);
      }
    } catch (_) {
      // Offline/server ধীর হলে local cache দিয়েই slot ভরবে।
    }
    final List<Question> sortedCands = byId.values.toList()
      ..sort((Question a, Question b) => a.id.compareTo(b.id));
    final List<Question> candidates = <Question>[];
    if (sortedCands.isNotEmpty) {
      final int mid = sortedCands.length ~/ 2;
      for (int d = 0; candidates.length < sortedCands.length; d++) {
        if (mid + d < sortedCands.length) candidates.add(sortedCands[mid + d]);
        if (d > 0 && mid - d >= 0) candidates.add(sortedCands[mid - d]);
      }
    }
    final Set<String> stems = <String>{};
    final List<Question> picked = <Question>[];
    // Q8 Poems/Q9 Stories (2026-12-27-bq): 8টা প্রশ্ন
    // আলাদা আলাদা poem/story থেকে — একই poem থেকে সব নয়।
    // Quoted title দিয়ে চেনা যায়; title না থাকলে বাধা নয়।
    final bool distinctSource =
        slot.label.contains('Poem') || slot.label.contains('Stories');
    String sourceKey(Question q) =>
        RegExp(r'"([^"]{3,})"').firstMatch(q.stem)?.group(1)?.toLowerCase() ??
        '';
    final Set<String> sourcesSeen = <String>{};
    for (final int pass in <int>[0, 1]) {
      for (final Question q in candidates) {
        if (picked.length >= slot.count) break;
        if (picked.any((Question e) => e.id == q.id)) continue;
        if (!stems.add(q.stem.trim().toLowerCase())) continue;
        final String key = distinctSource ? sourceKey(q) : '';
        if (pass == 0 && key.isNotEmpty && !sourcesSeen.add(key)) {
          stems.remove(q.stem.trim().toLowerCase());
          continue;
        }
        picked.add(_slotQuestion(q, slot, first: picked.isEmpty));
      }
    }
    return picked;
  }

  Future<void> _generateStandard() async {
    if (_generating) return;
    final int token = ++_genToken;
    final int classNo = _classNo;
    final String division = _division;
    final String subject = _subject;
    final Set<String> sources = Set<String>.of(_sources);
    final List<StandardEnglishSlot> slots = <StandardEnglishSlot>[
      for (final StandardEnglishSlot slot
          in standardEnglishSlots(classNo, subject))
        if ((_slotCounts['$classNo|$subject|${standardSlotKey(slot)}'] ??
                slot.count) >
            0)
          standardSlotWithCount(
              slot,
              _slotCounts['$classNo|$subject|${standardSlotKey(slot)}'] ??
                  slot.count),
    ];
    if (slots.isEmpty) return;
    setState(() {
      _generating = true;
      _standardMissing = <String>[];
      _standardMarks = 0;
      _standardProgress = tr('Passage বাছাই হচ্ছে…', 'Choosing passages…');
    });
    try {
      final Random rnd = Random();
      final List<String> missing = <String>[];
      final Map<StandardEnglishSlot, List<Question>> bySlot =
          <StandardEnglishSlot, List<Question>>{};
      final List<StandardEnglishSlot> passageSlots = slots
          .where((StandardEnglishSlot s) => s.passageKind.isNotEmpty)
          .toList();
      if (passageSlots.isNotEmpty) {
        List<Map<dynamic, dynamic>> passages = const [];
        try {
          passages = await _loadStandardPassages(classNo, subject);
        } catch (_) {}
        if (!mounted || token != _genToken) return;
        final List<Question> pq = _standardPassageQuestions(
          passages: passages,
          slots: passageSlots,
          classNo: classNo,
          subject: subject,
          sources: sources,
          missing: missing,
          rnd: rnd,
        );
        for (final StandardEnglishSlot s in passageSlots) {
          bySlot[s] = pq
              .where(
                  (Question q) => q.chapter.startsWith('${s.q} · ${s.label}'))
              .toList();
        }
        // Passage block নিজের slot-এর আগে (Seen/Unseen
        // আলাদা, bx)।
        for (final Question block
            in pq.where((Question q) => q.type == 'passage')) {
          for (final StandardEnglishSlot s in passageSlots) {
            if ((bySlot[s] ?? const <Question>[])
                .any((Question q) => q.passageId == block.id)) {
              bySlot[s] = <Question>[block, ...bySlot[s]!];
              break;
            }
          }
        }
        if (mounted && token == _genToken) {
          setState(() => _standardProgress =
              tr('বাকি Q-slot বাছাই হচ্ছে…', 'Choosing the other Q-slots…'));
        }
        // HSC Q2/Q3 passage-এ না থাকলে database slot দিয়ে
        // পূরণের চেষ্টা (missing তালিকা থেকে তখন বাদ)।
        for (final StandardEnglishSlot s in passageSlots) {
          if ((bySlot[s]?.length ?? 0) < s.count && s.chapter.isNotEmpty) {
            final List<Question> fill = await _standardDatabaseSlot(
              slot: s,
              classNo: classNo,
              division: division,
              subject: subject,
              sources: sources,
              rnd: rnd,
            );
            if (!mounted || token != _genToken) return;
            if (fill.isNotEmpty) {
              // Supplement, replace নয় (bx)।
              final List<Question> cur = bySlot[s] ?? <Question>[];
              final Set<String> haveIds = cur.map((Question q) => q.id).toSet();
              final int realCur =
                  cur.where((Question q) => q.type != 'passage').length;
              int add = s.count - realCur;
              for (final Question q in fill) {
                if (add <= 0) break;
                if (haveIds.add(q.id)) {
                  cur.add(q);
                  add--;
                }
              }
              bySlot[s] = cur;
              if (cur.where((Question q) => q.type != 'passage').length >=
                  s.count) {
                missing.removeWhere(
                    (String m) => m.startsWith('${s.q} ${s.label}'));
              }
            }
          }
        }
      }
      final List<StandardEnglishSlot> dbSlots = slots
          .where((StandardEnglishSlot s) => s.passageKind.isEmpty)
          .toList();
      // একসঙ্গে সব slot নয় — ৪টা করে batch (slowness নয়)।
      for (int i = 0; i < dbSlots.length; i += 4) {
        final List<StandardEnglishSlot> batch =
            dbSlots.skip(i).take(4).toList();
        final List<List<Question>> results = await Future.wait<List<Question>>(
            batch.map((StandardEnglishSlot s) => _standardDatabaseSlot(
                  slot: s,
                  classNo: classNo,
                  division: division,
                  subject: subject,
                  sources: sources,
                  rnd: rnd,
                )));
        if (!mounted || token != _genToken) return;
        for (int j = 0; j < batch.length; j++) {
          bySlot[batch[j]] = results[j];
          if (results[j].length < batch[j].count) {
            missing.add(
                '${batch[j].q} ${batch[j].label} (${results[j].length}/${batch[j].count})');
          }
        }
      }
      final List<Question> out = <Question>[];
      final Set<String> usedIds = <String>{};
      int marks = 0;
      for (final StandardEnglishSlot s in slots) {
        final List<Question> qs = bySlot[s] ?? const <Question>[];
        final int real = qs.where((Question q) => q.type != 'passage').length;
        if (real > 0) {
          final int cap = s.answerCount;
          marks += (s.marks * (real < cap ? real : cap) / cap).round();
        }
        for (final Question q in qs) {
          // একই প্রশ্ন দুই slot-এ নয় (আগে id#Q clone হতো)।
          if (usedIds.add(q.id)) out.add(q);
        }
      }
      if (!mounted || token != _genToken) return;
      setState(() {
        _generated = out;
        _lastPool = out;
        _showCount = 80;
        _standardMissing = missing;
        _standardProgress = '';
        _standardMarks = marks;
      });
      if (missing.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'কিছু slot-এ প্রশ্ন পাওয়া যায়নি: ${missing.join(', ')}',
                'Some slots have no questions yet: ${missing.join(', ')}'))));
      }
    } catch (_) {
      if (mounted && token == _genToken) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'Standard প্রশ্ন বানানো যায়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
                'Standard question could not be made — check internet and retry'))));
      }
    } finally {
      if (mounted && token == _genToken && _generating) {
        setState(() => _generating = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    // Auto-তে download জিজ্ঞেস করে হয় (generate-এর সময় popup)।
  }

  void _clearGenerated() {
    _genToken++;
    if (_generated.isNotEmpty) _generated = <Question>[];
    _standardMissing = <String>[];
    _standardMarks = 0;
  }

  // পুরো subject shuffle/list copy নয়: database থেকে সীমিত
  // পেজ pool + cache, এক pass-এ reservoir sampling। যেকোনো
  // error-এও _generating আটকে থাকবে না (try/finally), আর
  // বাতিল বাটনে মাঝপথে থামানো যাবে (akter, ২০২৬-১২-২২)।
  Future<void> _generate() async {
    if (_generating) return;
    final int totalWant = _counts.values.fold(0, (int a, int b) => a + b);
    if (totalWant == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('আগে কয়টা প্রশ্ন লাগবে তা বাছো',
              'Choose how many questions you need first'))));
      return;
    }
    // Snapshot: generate চলার মধ্যে chip/dropdown বদলালে পুরনো
    // ফলাফল নতুন বাছাইয়ের সঙ্গে মিশবে না।
    final int token = ++_genToken;
    final int classNo = _classNo;
    final String division = _division;
    final String subject = _subject;
    final String chapter = _chapter;
    final String subChapter = _subChapter;
    final Set<String> sources = Set<String>.of(_sources);
    final Map<String, int> counts = Map<String, int>.of(_counts);
    setState(() => _generating = true);
    try {
      // পুরো বিষয় download নয় (akter, ২০২৬-১২-২২): অধ্যায়
      // বাছা থাকলে শুধু ওই অধ্যায় download-এর প্রস্তাব
      // (percentসহ), নাহলে database থেকে পেজ ধরে pool আসবে।
      if (false &&
          chapter.isNotEmpty &&
          !Store.instance.isChapterDownloaded(classNo, subject, chapter)) {
        final bool? want = await showDialog<bool>(
          context: context,
          builder: (BuildContext c) => AlertDialog(
            title: Text(tr('অধ্যায়টা download করা নেই',
                'This chapter is not downloaded')),
            content: Text(tr(
                'শুধু এই অধ্যায়টা download করলে পরে offline-এও প্রশ্ন বানানো যাবে। Download করবা? না করলেও database থেকে প্রশ্ন এসে Auto চলবে।',
                'Download just this chapter for offline use? Auto also works directly from the database.')),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(c).pop(false),
                child:
                    Text(tr('না, database দিয়েই বানাও', 'No, use database')),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.of(c).pop(true),
                icon: const Icon(Icons.download_outlined),
                label: Text(tr('অধ্যায় download', 'Download chapter')),
              ),
            ],
          ),
        );
        if (!mounted || token != _genToken) return;
        if (want == true) {
          await showPackDownloading(
            context,
            AuthController.instance
                .downloadChapter(classNo, subject, chapter, division: division),
            chapter,
            retry: () => AuthController.instance
                .downloadChapter(classNo, subject, chapter, division: division),
          );
          if (!mounted || token != _genToken) return;
        }
      }
      // Database থেকে type ধরে সীমিত পেজ pool (parallel,
      // timeoutসহ); download করা অধ্যায়ের প্রশ্ন cache-এ আছে।
      // Pool cache-এ merge হয় না — merge-এর পুরো-তালিকা
      // rebuild + বিষয় encode-ই hang/crash করত।
      final List<Question> fetched =
          await AuthController.instance.fetchAutoPool(
        classNo: classNo,
        division: division,
        subject: subject,
        chapter: chapter,
        sources: expandSourcesForServer(sources),
        counts: counts,
        subChapter: subChapter,
      );
      if (!mounted || token != _genToken) return;
      await Future<void>.delayed(Duration.zero);
      final Map<String, bool> divisionOk = <String, bool>{};
      // Perf (akter, ২০২৬-১২-২৪ Auto আবার slow): cache-এর
      // পুরো বিষয় (হাজার হাজার) pool-এ ঢুকিয়ে scan নয়।
      // Database pool যথেষ্ট হলে cache ছোঁয়াই নয়; কম হলে
      // cache থেকে stride-sample সর্বোচ্চ ৬০০টা।
      final List<Question> cached =
          Store.instance.questionsForSubject(classNo, subject);
      final int poolCap = totalWant * 30 < 300 ? 300 : totalWant * 30;
      final List<Question> pool = <Question>[...fetched];
      if (pool.length < poolCap && cached.isNotEmpty) {
        final int room = poolCap - pool.length;
        if (cached.length <= room) {
          pool.addAll(cached);
        } else {
          final double step = cached.length / room;
          for (int i = 0; i < room; i++) {
            pool.add(cached[(i * step).floor()]);
          }
        }
      }
      final List<Question> out = autoPickQuestions(
        pool: pool,
        counts: counts,
        accept: (Question q) {
          if (!questionMatchesSubject(q, classNo, subject)) return false;
          if (!autoSourcesMatch(sources, q.source)) return false;
          if (!chapterMatches(q.chapter, chapter)) return false;
          if (!subChapterMatches(q.subChapter, subChapter)) return false;
          if (classNo > 8) {
            final bool ok = divisionOk.putIfAbsent(
                q.division,
                () => subjectVisibleInDivision(
                    classNo, q.subject, q.division, division));
            if (!ok) return false;
          }
          return true;
        },
      );
      if (!mounted || token != _genToken) return;
      setState(() {
        _lastPool = pool;
        _generated = out;
        _showCount = 15;
      });
      if (out.isNotEmpty && out.length < totalWant) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'চেয়েছিলে ${numStr(totalWant)}টি, পাওয়া গেছে ${numStr(out.length)}টি — এই source/অধ্যায়ে আর নেই',
                'You asked for $totalWant, found ${out.length} — no more in this source/chapter'))));
      }
      if (out.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(sources.contains('')
                ? tr(
                    'প্রশ্ন পাওয়া যায়নি — ইন্টারনেট দেখে আবার চেষ্টা করো, অথবা এই ক্লাস/বিষয়ে এখনো প্রশ্ন নেই',
                    'No questions loaded — check internet and retry, or none exist yet')
                : tr(
                    'এই source-এ এই ক্লাস/বিষয়ে প্রশ্ন নেই — অন্য source বাছো',
                    'No questions from this source in this class/subject — pick another source'))));
      }
    } catch (_) {
      // Raw error নয়, plain বার্তা + আবার চেষ্টা করা যাবে।
      if (mounted && token == _genToken) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'Auto প্রশ্ন বানানো যায়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
                'Auto questions could not be made — check internet and retry'))));
      }
    } finally {
      if (mounted && token == _genToken && _generating) {
        setState(() => _generating = false);
      }
    }
  }

  void _cancelGenerate() {
    _genToken++;
    if (_generating) setState(() => _generating = false);
  }

  bool _savingSet = false;

  Future<void> _saveSet() async {
    if (_savingSet) return;
    FocusScope.of(context).unfocus();
    final String name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('আগে সেটের নাম লেখো', 'Write a set name first'))));
      return;
    }
    if (_generated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              tr('কোনো প্রশ্ন বানানো হয়নি', 'No questions generated yet'))));
      return;
    }
    _savingSet = true;
    // Standard/Auto প্রশ্ন server/pack থেকে এলে local bank-এ
    // না থাকলে সেভ করা সেট খুললে প্রশ্ন হারিয়ে যেত।
    await Store.instance
        .mergeRemotePack(_generated, Store.instance.tombstoneIds);
    bool savedOk = false;
    try {
      savedOk = await Store.instance.addSet(QuestionSet(
        id: Store.instance.newId(),
        name: name,
        questionIds: _generated.map((Question q) => q.id).toList(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
    } catch (_) {
      savedOk = false;
    }
    if (!savedOk) {
      _savingSet = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('সেট সেভ হয়নি — আবার চেষ্টা করো',
                'Set could not be saved — please try again'))));
      }
      return;
    }
    exameliaTab.value = 3;
    if (mounted) {
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
      messenger.showSnackBar(SnackBar(
          content:
              Text(tr('“$name” সেট সেভ হয়েছে ✓', '“$name” set saved ✓'))));
    }
  }

  /// Auto-র প্রশ্ন আগের সেভ করা সেটে যোগ (যেমন ৪.১-এর
  /// সেটে ৪.২-এর প্রশ্ন — মোট বাড়বে, duplicate নয়)।
  Future<void> _addToExistingSet() async {
    if (_savingSet) return;
    if (_generated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              tr('কোনো প্রশ্ন বানানো হয়নি', 'No questions generated yet'))));
      return;
    }
    final QuestionSet? target = await pickSavedSet(context,
        title: tr('কোন সেটে যোগ করবে?', 'Add to which set?'));
    if (target == null || !mounted) return;
    _savingSet = true;
    await Store.instance
        .mergeRemotePack(_generated, Store.instance.tombstoneIds);
    final (bool ok, int added) = await Store.instance
        .addQuestionsToSet(target.id, _generated.map((Question q) => q.id));
    _savingSet = false;
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('সেটে যোগ সেভ হয়নি — আবার চেষ্টা করো',
              'Could not save the addition — please try again'))));
      return;
    }
    final int total = Store.instance.sets
        .firstWhere((QuestionSet e) => e.id == target.id)
        .questionIds
        .length;
    exameliaTab.value = 3;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
    messenger.showSnackBar(SnackBar(
        content: Text(added == 0
            ? tr(
                '“${target.name}” সেটে এই প্রশ্নগুলো আগেই আছে — মোট ${numStr(total)}টি',
                'These questions are already in “${target.name}” — $total total')
            : tr(
                '“${target.name}” সেটে ${numStr(added)}টি যোগ হয়েছে ✓ মোট ${numStr(total)}টি',
                'Added $added to “${target.name}” ✓ $total total'))));
  }

  void _swapGenerated(int i) {
    final Question old = _generated[i];
    final Set<String> have = _generated.map((Question q) => q.id).toSet();
    final Set<String> stems =
        _generated.map((Question q) => q.stem.trim().toLowerCase()).toSet();
    final Random rnd = Random();
    Question? pick;
    int seenCount = 0;
    final List<Question> swapPool = _lastPool.isNotEmpty
        ? _lastPool
        : Store.instance.questionsForSubject(_classNo, _subject);
    for (final Question q in swapPool) {
      if (have.contains(q.id) || q.type != old.type) continue;
      if (!questionMatchesSubject(q, _classNo, _subject)) continue;
      if (!autoSourcesMatch(_sources, q.source)) continue;
      if (!chapterMatches(q.chapter, _chapter)) continue;
      if (!subChapterMatches(q.subChapter, _subChapter)) continue;
      if (stems.contains(q.stem.trim().toLowerCase())) continue;
      seenCount++;
      if (rnd.nextInt(seenCount) == 0) pick = q;
    }
    if (pick == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('বদলির মতো একই ধরনের প্রশ্ন নেই',
              'No same-type question to swap'))));
      return;
    }
    setState(() => _generated[i] = pick!);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String subsKey =
        '$_classNo|$_division|$_englishVersion|${Store.instance.questions.length}';
    if (_subsKey != subsKey) {
      _subsKey = subsKey;
      _subsCache = subjectsForVersion(
          Store.instance.subjectsWithRemote(_classNo, _division),
          englishVersion: _englishVersion);
    }
    final List<String> subs = _subsCache;
    final String? subjectValue = safeDropdownValue(_subject, subs);
    if (subjectValue != null) _subject = subjectValue;
    // English 1st/2nd-এ MCQ/CQ/Short নয় — slot/type তালিকাই
    // default, Full Standard select না থাকলেও (akter 2026-12-28)।
    _standard = isStandardEnglishAuto(_classNo, _subject);
    final String chapsKey =
        '$_classNo|$_subject|${Store.instance.questions.length}';
    if (_chapsKey != chapsKey) {
      _chapsKey = chapsKey;
      _chapsCache = Store.instance.chaptersWithRemote(_subject, _classNo);
    }
    final List<String> chapters = _chapsCache;
    Widget stepper(String type, String label, IconData icon) {
      // StatefulBuilder: +/- চাপলে শুধু এই stepper-টাই rebuild হয়।
      // আগে parent setState-এ পুরো screen + বানানো সব কার্ডের
      // MathText আবার parse/layout হতো — ১৩–১৫ পর্যন্ত তুলতেই
      // প্রতিটা tap স্লো লাগত (akter, ২০২৬-১২-২১)।
      // সংখ্যায় tap করে numeric keyboard-এ টাইপও করা যাবে,
      // +/- চেপে ধরে রাখলে বাড়তে/কমতে থাকবে (০-এর নিচে নয়)।
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) => Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: LayoutBuilder(builder: (context, c) {
              final labelW = Expanded(
                  child: Text(label,
                      softWrap: true,
                      style:
                          TextStyle(fontWeight: FontWeight.w700, color: kInk)));
              final iconW = CircleAvatar(
                  backgroundColor: kSoft, child: Icon(icon, color: kPrimary));
              final stepW = NumericStepper(
                value: _counts[type] ?? 0,
                min: 0,
                max: 100,
                onChanged: (int v) {
                  setLocal(() => _counts[type] = v);
                  if (_generated.isNotEmpty) {
                    setState(_clearGenerated);
                  }
                },
              );
              return c.maxWidth < 430
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          Row(children: [
                            iconW,
                            const SizedBox(width: 12),
                            labelW
                          ]),
                          Align(alignment: Alignment.centerRight, child: stepW)
                        ])
                  : Row(children: [
                      iconW,
                      const SizedBox(width: 12),
                      labelW,
                      stepW
                    ]);
            }),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(tr('Auto প্রশ্ন বানাও', 'Make auto questions')),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            cacheExtent: 600,
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SectionTitle(tr('ক্লাস ও বিভাগ', 'Class and division')),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final int c in classOptions)
                            ChoiceChip(
                              label: Text(classShortLabel(c)),
                              selected: _classNo == c,
                              selectedColor: kPrimary,
                              labelStyle: TextStyle(
                                  color: _classNo == c ? kOnPrimary : kPrimary),
                              backgroundColor: kSurface,
                              side: BorderSide(color: kBorder),
                              onSelected: (_) => setState(() {
                                _classNo = c;
                                _chapter = '';
                                _subChapter = '';
                                _clearGenerated();
                              }),
                            ),
                        ],
                      ),
                      if (_classNo > 8) ...<Widget>[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: divisions.map((String d) {
                            final bool on = _division == d;
                            return ChoiceChip(
                              avatar: Icon(divisionIcon(d),
                                  size: 17, color: on ? kOnPrimary : kPrimary),
                              label: Text(divisionLabel(d)),
                              selected: on,
                              selectedColor: kPrimary,
                              labelStyle:
                                  TextStyle(color: on ? kOnPrimary : kPrimary),
                              backgroundColor: kSurface,
                              side: BorderSide(color: kBorder),
                              onSelected: (_) => setState(() {
                                _division = d;
                                _chapter = '';
                                _subChapter = '';
                                _clearGenerated();
                              }),
                            );
                          }).toList(),
                        ),
                      ],
                      SectionTitle(
                          tr('বিষয় ও অধ্যায়', 'Subject and chapter')),
                      VersionMenu(
                        englishVersion: _englishVersion,
                        onChanged: (bool v) => setState(() {
                          _englishVersion = v;
                          _subject =
                              versionCounterpart(_subject, englishVersion: v) ??
                                  _subject;
                          _chapter = '';
                          _subChapter = '';
                          _clearGenerated();
                        }),
                      ),
                      const SizedBox(height: 10),
                      if (subjectValue == null)
                        Text(tr('এই ক্লাস/বিভাগে এখনো বিষয় নেই',
                            'No subjects in this class/division yet'))
                      else
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey<String>('auto-subject-$_subject'),
                          initialValue: subjectValue,
                          decoration: InputDecoration(
                              labelText: tr('বিষয়', 'Subject')),
                          items: subs
                              .map((String s) => DropdownMenuItem<String>(
                                  value: s, child: Text(s)))
                              .toList(),
                          onChanged: (String? v) {
                            setState(() {
                              _subject = v ?? _subject;
                              _chapter = '';
                              _subChapter = '';
                              _clearGenerated();
                            });
                            // download জিজ্ঞেস করে generate-এ হবে।
                          },
                        ),
                      if (isStandardEnglishAuto(
                          _classNo, _subject)) ...<Widget>[
                        const SizedBox(height: 10),
                        Card(
                          color: kSoft,
                          child: SwitchListTile(
                            value: _standard,
                            onChanged: (bool v) => setState(() {
                              _standard = v;
                              _chapter = '';
                              _clearGenerated();
                            }),
                            title: Text(
                                tr('Full Standard Question · পূর্ণমান ${numStr(standardEnglishSlots(_classNo, _subject).fold(0, (int a, StandardEnglishSlot e) => a + e.marks))}',
                                    'Full Standard Question · ${standardEnglishSlots(_classNo, _subject).fold(0, (int a, StandardEnglishSlot e) => a + e.marks)} marks'),
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, color: kInk)),
                            subtitle: Text(tr(
                                'Marks Distribution + Sample অনুযায়ী প্রতিটি Q-slot ধরে পুরো প্রশ্ন',
                                'Whole paper slot by slot, following Marks Distribution + Sample')),
                          ),
                        ),
                      ],
                      if (!_standard) ...<Widget>[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey<String>('auto-chapter-$_chapter'),
                          initialValue:
                              chapters.contains(_chapter) ? _chapter : '',
                          decoration: InputDecoration(
                              labelText: tr('অধ্যায়', 'Chapter')),
                          items: <DropdownMenuItem<String>>[
                            DropdownMenuItem<String>(
                                value: '',
                                child: Text(tr('সব অধ্যায়', 'All chapters'))),
                            ...chapters.map((String ch) =>
                                DropdownMenuItem<String>(
                                    value: ch, child: Text(ch))),
                          ],
                          onChanged: (String? v) => setState(() {
                            _chapter = v ?? '';
                            _subChapter = '';
                            _clearGenerated();
                          }),
                        ),
                        if (_chapter.isNotEmpty &&
                            Store.instance
                                .subChaptersFor(_classNo, _subject, _chapter)
                                .isNotEmpty)
                          SubChapterChips(
                            options: Store.instance
                                .subChaptersFor(_classNo, _subject, _chapter),
                            selected: _subChapter,
                            onSelected: (String v) => setState(() {
                              _subChapter = v;
                              _clearGenerated();
                            }),
                          ),
                      ],
                      SectionTitle(tr('কোন source থেকে প্রশ্ন বানাবা',
                          'Which source to make questions from')),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final (String value, String bn, String en)
                              in autoSourceOptionsFor(_classNo,
                                  subject: _subject))
                            ChoiceChip(
                              label: Text(tr(bn, en)),
                              selected: _sources.contains(value) &&
                                  !autoSourceChipDisabled(_classNo, value),
                              selectedColor: kPrimary,
                              labelStyle: TextStyle(
                                  color: autoSourceChipDisabled(_classNo, value)
                                      ? kMuted.withValues(alpha: 0.55)
                                      : _sources.contains(value)
                                          ? kOnPrimary
                                          : kPrimary),
                              backgroundColor: kSurface,
                              side: BorderSide(color: kBorder),
                              onSelected: autoSourceChipDisabled(
                                      _classNo, value)
                                  ? null
                                  : (_) => setState(() {
                                        _sources =
                                            toggleAutoSource(_sources, value);
                                        _clearGenerated();
                                      }),
                            ),
                        ],
                      ),
                      if (_standard) ...<Widget>[
                        SectionTitle(tr(
                            'Standard Q-slot তালিকা — সংখ্যা বদলালে কম/বেশি, ০ দিলে বাদ',
                            'Standard Q-slot list — change count for fewer/more, 0 excludes')),
                        for (final StandardEnglishSlot slot
                            in standardEnglishSlots(_classNo, _subject))
                          Builder(builder: (BuildContext context) {
                            final String key =
                                '$_classNo|$_subject|${standardSlotKey(slot)}';
                            final int n = _slotCounts[key] ?? slot.count;
                            final StandardEnglishSlot shown =
                                standardSlotWithCount(slot, n);
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              color: n == 0 ? kSurface : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 0),
                                child: Row(children: <Widget>[
                                  Expanded(
                                    child: Text(
                                        '${slot.q} · ${slot.label} · ${numStr(shown.marks)}',
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: n == 0 ? kMuted : kInk,
                                            decoration: n == 0
                                                ? TextDecoration.lineThrough
                                                : null)),
                                  ),
                                  NumericStepper(
                                    value: n,
                                    min: 0,
                                    max: slot.wholeTable ? 1 : 20,
                                    fontSize: 13,
                                    onChanged: (int v) => setState(() {
                                      _slotCounts[key] = v;
                                      _clearGenerated();
                                    }),
                                  ),
                                ]),
                              ),
                            );
                          }),
                      ] else ...<Widget>[
                        SectionTitle(tr(
                            'কোন ধরনের কয়টা প্রশ্ন', 'How many of each type')),
                        stepper('mcq', 'MCQ', Icons.checklist),
                        stepper('cq', tr('সৃজনশীল', 'Creative (CQ)'),
                            Icons.edit_note),
                        stepper('short', tr('সংক্ষিপ্ত', 'Short'),
                            Icons.short_text),
                        Builder(builder: (BuildContext context) {
                          final String sig =
                              '$_classNo|$_division|$_subject|$_chapter|$_subChapter|${(_sources.toList()..sort()).join(',')}|${Store.instance.dataVersion.value}';
                          if (sig != _poolSig) {
                            _poolSig = sig;
                            _poolCounts = <String, int>{};
                            for (final Question q in Store.instance
                                .questionsForSubject(_classNo, _subject)) {
                              if (!questionMatchesSubject(
                                  q, _classNo, _subject)) {
                                continue;
                              }
                              if (!autoSourcesMatch(_sources, q.source))
                                continue;
                              if (!chapterMatches(q.chapter, _chapter)) {
                                continue;
                              }
                              if (!subChapterMatches(
                                  q.subChapter, _subChapter)) {
                                continue;
                              }
                              if (_classNo > 8 &&
                                  !subjectVisibleInDivision(_classNo, q.subject,
                                      q.division, _division)) {
                                continue;
                              }
                              _poolCounts[q.type] =
                                  (_poolCounts[q.type] ?? 0) + 1;
                            }
                          }
                          final int total = _poolCounts.values
                              .fold(0, (int a, int b) => a + b);
                          return Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              tr('এই বাছাইয়ে মোট ${numStr(total)}টি প্রশ্ন আছে (MCQ ${numStr(_poolCounts['mcq'] ?? 0)} · সৃজনশীল ${numStr(_poolCounts['cq'] ?? 0)} · সংক্ষিপ্ত ${numStr(_poolCounts['short'] ?? 0)})',
                                  'This selection has $total questions (MCQ ${_poolCounts['mcq'] ?? 0} · CQ ${_poolCounts['cq'] ?? 0} · Short ${_poolCounts['short'] ?? 0})'),
                              style: TextStyle(color: kMuted, fontSize: 12.5),
                            ),
                          );
                        }),
                      ],
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: _generating
                            ? null
                            : (_standard ? _generateStandard : _generate),
                        icon: _generating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.auto_awesome),
                        label: Text(_generating
                            ? tr('বানানো হচ্ছে…', 'Making…')
                            : _standard
                                ? tr('Full Standard প্রশ্ন বানাও',
                                    'Make full standard question')
                                : tr('প্রশ্ন বানাও', 'Make questions')),
                      ),
                      if (_generating &&
                          _standardProgress.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 6),
                        Text(_standardProgress,
                            style: TextStyle(
                                color: kMuted, fontWeight: FontWeight.w700)),
                      ],
                      if (_generating)
                        TextButton.icon(
                          onPressed: _cancelGenerate,
                          icon: const Icon(Icons.close, size: 17),
                          label: Text(tr('বাতিল করো', 'Cancel')),
                        ),
                      if (_generated.isNotEmpty &&
                          !widget.pickForExam) ...<Widget>[
                        TextField(
                          controller: _name,
                          // নাম লিখলে rebuild নয়
                          decoration: InputDecoration(
                            labelText: tr('সেটের নাম *', 'Set name *'),
                            hintText: tr('যেমন: Auto মডেল টেস্ট ১',
                                'e.g. Auto Model Test 1'),
                            helperText: _name.text.trim().isEmpty
                                ? tr('নাম লিখলেই Preview আর Save চালু হবে',
                                    'Write a name to enable Preview and Save')
                                : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (_generated.isNotEmpty)
                        SectionTitle(_standard
                            ? tr(
                                'Standard প্রশ্ন · পূর্ণমান ${numStr(_standardMarks)}/${numStr(standardEnglishSlots(_classNo, _subject).fold(0, (int a, StandardEnglishSlot e) => a + e.marks))}',
                                'Standard question · Full marks $_standardMarks/${standardEnglishSlots(_classNo, _subject).fold(0, (int a, StandardEnglishSlot e) => a + e.marks)}')
                            : tr(
                                'বানানো প্রশ্ন (${numStr(_generated.length)}টি) · পূর্ণমান ${numStr(_generated.fold(0, (int a, Question q) => a + (q.type == 'cq' ? 10 : q.type == 'short' ? 2 : 1)))}',
                                'Generated questions (${numStr(_generated.length)}) · Full marks ${_generated.fold(0, (int a, Question q) => a + (q.type == 'cq' ? 10 : q.type == 'short' ? 2 : 1))}')),
                      if (_standard && _standardMissing.isNotEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: kAmberSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: kAmber, width: 1.6)),
                          child: Text(
                              tr('এই slot-গুলোতে এখনো প্রশ্ন নেই: ${_standardMissing.join(', ')}',
                                  'No questions yet for: ${_standardMissing.join(', ')}'),
                              style: TextStyle(
                                  color: kInk, fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ),
              ),
              // Lazy sliver: screen-এ যতটা দেখা যায় তত card-ই
              // build হয় — সব card একবারে নয় (ANR-এর কারণ ছিল)।
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: min(_showCount, _generated.length),
                  itemBuilder: (BuildContext context, int i) => RepaintBoundary(
                    key: ValueKey<String>('auto-${_generated[i].id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (_standard &&
                            _generated[i].type != 'passage' &&
                            (i == 0 ||
                                _generated[i - 1].chapter !=
                                    _generated[i].chapter))
                          SectionTitle(
                              '${_generated[i].chapter} · ${englishPatternSlotFor(classNo: _generated[i].classNo, subject: _generated[i].subject, chapter: _generated[i].chapter)?.marksText ?? ''}'),
                        QuestionCard(
                            question: _generated[i],
                            number: i + 1,
                            showAnswer: false),
                        if (!_standard)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: <Widget>[
                              TextButton.icon(
                                onPressed: () => _swapGenerated(i),
                                icon: const Icon(Icons.swap_horiz, size: 17),
                                label: Text(tr('বদলি', 'Swap')),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    setState(() => _generated.removeAt(i)),
                                icon: const Icon(Icons.close, size: 17),
                                label: Text(tr('বাদ দাও', 'Remove')),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                    16, 8, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (_generated.isNotEmpty &&
                          _showCount < _generated.length)
                        OutlinedButton(
                          onPressed: () => setState(() => _showCount += 15),
                          child: Text(tr(
                              'আরো দেখাও (${numStr(_generated.length - _showCount)}টি বাকি)',
                              'Show more (${_generated.length - _showCount} left)')),
                        ),
                      if (_generated.isNotEmpty && widget.pickForExam)
                        ElevatedButton.icon(
                          onPressed: () => Navigator.of(context)
                              .pop(List<Question>.of(_generated)),
                          icon: const Icon(Icons.add_task),
                          label: Text(tr(
                              'পরীক্ষায় যোগ করো (${numStr(_generated.length)}টি)',
                              'Add to exam (${_generated.length})')),
                        ),
                      if (_generated.isNotEmpty &&
                          !widget.pickForExam) ...<Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  if (_name.text.trim().isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                            content: Text(tr(
                                                'আগে সেটের নাম লেখো',
                                                'Write a set name first'))));
                                    return;
                                  }
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PaperPreviewScreen(
                                        title: _name.text.trim(),
                                        questions:
                                            List<Question>.of(_generated),
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.description_outlined),
                                label: Text(
                                    tr('A4 প্রশ্নপত্র', 'A4 question paper')),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PracticeScreen(
                                        title: tr(
                                            'Auto প্র্যাকটিস', 'Auto practice'),
                                        questions:
                                            List<Question>.of(_generated),
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.play_arrow),
                                label: Text(tr('প্র্যাকটিস', 'Practice')),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          onPressed: _saveSet,
                          icon: const Icon(Icons.save),
                          label: Text(tr('সেট সেভ করো', 'Save set')),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _addToExistingSet,
                          icon: const Icon(Icons.playlist_add),
                          label: Text(
                              tr('আগের সেটে যোগ করো', 'Add to a saved set')),
                        ),
                      ],
                    ],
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

/// Self Test চলমান পরীক্ষার session (akter, ২০২৬-১২-২৩):
/// শুরু হলে শেষের সময় (endAt) ফোনে save থাকে — app বন্ধ/
/// background-এ গেলেও সময় চলতেই থাকে, ফিরলে বাকি সময়
/// দেখায়, সময় পেরিয়ে গেলে auto-submit হয়। প্রশ্নগুলোও
/// session-এ থাকে (server pool থেকে আসা প্রশ্ন cache-এ
/// নাও থাকতে পারে), দেওয়া উত্তরসহ — MCQ উত্তর lock থাকে।
const String selfTestSessionKey = 'examelia_selftest_session_v1';

Future<Map<String, dynamic>?> loadSelfTestSession() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(selfTestSessionKey);
    if (raw == null || raw.isEmpty) return null;
    final dynamic decoded = jsonDecode(raw);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  } catch (_) {}
  return null;
}

Future<void> clearSelfTestSession() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(selfTestSessionKey);
  } catch (_) {}
}

/// Self Test setup — প্রশ্ন সংখ্যা, সময়, তারপর টাইমারসহ পরীক্ষা।
class SelfTestSetupScreen extends StatefulWidget {
  const SelfTestSetupScreen({super.key});
  @override
  State<SelfTestSetupScreen> createState() => _SelfTestSetupScreenState();
}

class _SelfTestSetupScreenState extends State<SelfTestSetupScreen> {
  Map<String, dynamic>? _resume;

  @override
  void initState() {
    super.initState();
    _loadResume();
  }

  Future<void> _loadResume() async {
    final Map<String, dynamic>? session = await loadSelfTestSession();
    if (mounted) setState(() => _resume = session);
  }

  Future<void> _openResume() async {
    final Map<String, dynamic>? session = _resume;
    if (session == null) return;
    final List<Question> qs =
        ((session['questions'] as List<dynamic>?) ?? <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) =>
                Question.fromJson(Map<String, dynamic>.from(e)))
            .where((Question q) => selfTestTypeAllowed(q.type))
            .toList();
    if (qs.isEmpty) {
      await clearSelfTestSession();
      if (mounted) setState(() => _resume = null);
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SelfTestScreen(
        title: (session['title'] ?? 'Self Test').toString(),
        questions: qs,
        minutes: (session['minutes'] as num?)?.toInt() ?? qs.length,
        negative: (session['negative'] as num?)?.toDouble() ?? 0,
        endAtMs: (session['endAtMs'] as num?)?.toInt(),
        restoredAnswers: ((session['answers'] as Map<dynamic, dynamic>?) ??
                <dynamic, dynamic>{})
            .map((dynamic k, dynamic v) =>
                MapEntry<String, int>(k.toString(), (v as num).toInt())),
        restoredWritten: ((session['written'] as Map<dynamic, dynamic>?) ??
                <dynamic, dynamic>{})
            .map((dynamic k, dynamic v) =>
                MapEntry<String, String>(k.toString(), v.toString())),
      ),
    ));
    if (mounted) _loadResume();
  }

  int _classNo = 9;
  String _division = divisions.first;
  String _subject = 'গণিত';
  // অধ্যায়: '' = সব অধ্যায়। নির্দিষ্ট অধ্যায় বাছলে শুধু ওই
  // অধ্যায়ের প্রশ্ন; download করা না থাকলে শুরুতে percent
  // দেখিয়ে ওই অধ্যায়টাই download হয়ে তারপর পরীক্ষা খুলবে
  // (akter, ২০২৬-১২-২৩)।
  String _chapter = '';
  String _subChapter = '';
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  // ধরন: '' = MCQ + সংক্ষিপ্ত দুটোই; সৃজনশীল/CQ Self Test-এ
  // নেই (akter, ২০২৬-১২-২৩) — বাছাই/load/পরীক্ষা সবখানেই বাদ।
  String _type = '';
  // উৎস বাছাই Auto-র মতোই: '' = সব, একাধিক একসঙ্গে
  // (বোর্ড/বই/স্কুল-কলেজ/Extra) — server + download করা
  // pool দুটোতেই সত্যিই filter হয় (akter, ২০২৬-১২-২৩)।
  Set<String> _sources = <String>{''};
  int _count = 10;
  // Default সময় = প্রশ্নের সংখ্যার সমান মিনিট (MCQ/Short
  // দুটোতেই ১ মিনিট/প্রশ্ন); user নিজে বদলালে manual —
  // তারপর count বদলালেও সময় overwrite হবে না।
  int _minutes = selfTestDefaultMinutes(10);
  bool _minutesManual = false;
  double _negative = 0;

  // Download করা/cache pool-এর count cache: আগে build-এর
  // প্রতি setState-এ (stepper/chip tap) পুরো বিষয় scan হয়ে
  // _pool.length বের হতো — Self Test setup-ই আটকে যেত
  // (ANR, akter ২০২৬-১২-২৩)। এখন বাছাই/data বদলালেই
  // একবার হিসাব, বাকি build-এ cache।
  String _poolCountSig = '';
  int _poolCount = 0;

  bool _matches(Question e, {bool localSubject = false}) {
    if (!selfTestTypeAllowed(e.type)) return false;
    if (_type.isNotEmpty && e.type != _type) return false;
    if (!autoSourcesMatch(_sources, e.source)) return false;
    if (_classNo > 8 &&
        !subjectVisibleInDivision(_classNo, e.subject, e.division, _division)) {
      return false;
    }
    // Local scan-এ subject index থেকেই এসেছে — প্রতি প্রশ্নে
    // আবার subject match চালানোই বড় download-এর পর Self
    // Test আটকে দিত (akter, 2026-12-25)।
    if (!localSubject && !questionMatchesSubject(e, _classNo, _subject)) {
      return false;
    }
    if (_chapter.isNotEmpty && !chapterMatches(e.chapter, _chapter)) {
      return false;
    }
    if (!subChapterMatches(e.subChapter, _subChapter)) return false;
    return true;
  }

  int get _loadedCount {
    final String sig =
        '$_classNo|$_division|$_subject|$_chapter|$_subChapter|$_type|${(_sources.toList()..sort()).join(',')}|${Store.instance.dataVersion.value}';
    if (sig == _poolCountSig) return _poolCount;
    int n = 0;
    for (final Question e
        in Store.instance.questionsForSubject(_classNo, _subject)) {
      if (_matches(e, localSubject: true)) n++;
    }
    _poolCountSig = sig;
    _poolCount = n;
    return n;
  }

  // Subjects/chapters তালিকাও build-এ বারবার নয় (cache)।
  String _subsKey = '';
  List<String> _subsCache = <String>[];
  String _chapsKey = '';
  List<String> _chapsCache = <String>[];

  bool _starting = false;
  bool _downloadingChapter = false;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      // আগে সীমিত server pool: যথেষ্ট প্রশ্ন এলে পুরো অধ্যায়
      // download-এর অপেক্ষা নয়। Pool কম পড়লেই শুধু অধ্যায়
      // download (percentসহ) fallback হবে নিচে।
      final bool chapterNeedsDownload = _chapter.isNotEmpty &&
          !Store.instance.isChapterDownloaded(_classNo, _subject, _chapter);
      // পুরো বিষয় download নয়: database থেকে সীমিত পেজ pool
      // (parallel + timeout, cache-এ merge নয় — merge-ই
      // hang/crash করত, akter ২০২৬-১২-২২)।
      final List<Question> fetched =
          await AuthController.instance.fetchAutoPool(
        classNo: _classNo,
        division: _division,
        subject: _subject,
        chapter: _chapter,
        sources: expandSourcesForServer(_sources),
        // CQ কখনোই নয়; সব ধরনে MCQ + Short দুটোই আসবে।
        counts: _type.isEmpty
            ? <String, int>{'mcq': _count, 'short': _count}
            : <String, int>{_type: _count},
        subChapter: _subChapter,
      );
      if (!mounted) return;
      await Future<void>.delayed(Duration.zero);
      // Server pool + download করা pool এক pass-এ: পুরো বিষয়ের
      // copy list বানানো নয়, মিললেই reservoir-এ।
      // Speed (akter, 2026-12-25): author পুরো class download
      // করার পর local pool দশ হাজারের বেশি — পুরোটা scan
      // করলেই Self Test slow/ANR হয়ে exam থেকে বের করে দিত।
      // Server থেকে আনা সীমিত pool-এই যথেষ্ট প্রশ্ন থাকলে
      // local scan একদম নয়; না থাকলে capped scan (সর্বোচ্চ
      // 4000 দেখা, দরকারের 3 গুণ পেলেই থামা)।
      final Random rnd = Random();
      final List<Question> fetchedMatch = <Question>[
        for (final Question q in fetched)
          if (_matches(q)) q,
      ]..shuffle(rnd);
      final List<Question> pool = <Question>[];
      if (fetchedMatch.length >= _count) {
        pool.addAll(fetchedMatch.take(_count));
      } else {
        pool.addAll(fetchedMatch);
        final Set<String> have = pool.map((Question q) => q.id).toSet();
        int scanned = 0;
        for (final Question q
            in Store.instance.questionsForSubject(_classNo, _subject)) {
          if (pool.length >= _count * 3 || scanned >= 4000) break;
          scanned++;
          if (have.contains(q.id)) continue;
          if (!_matches(q, localSubject: true)) continue;
          have.add(q.id);
          pool.add(q);
          if (scanned % 700 == 0) {
            await Future<void>.delayed(Duration.zero);
            if (!mounted) return;
          }
        }
        pool.shuffle(rnd);
        if (pool.length > _count) pool.removeRange(_count, pool.length);
      }
      if (pool.length < _count && chapterNeedsDownload) {
        if (mounted) setState(() => _downloadingChapter = true);
        try {
          await AuthController.instance.downloadChapter(
            _classNo,
            _subject,
            _chapter,
            division: _division,
          );
          if (!mounted) return;
          final Set<String> have = pool.map((Question q) => q.id).toSet();
          for (final Question q
              in Store.instance.questionsForSubject(_classNo, _subject)) {
            if (pool.length >= _count) break;
            if (have.contains(q.id) || !_matches(q, localSubject: true)) {
              continue;
            }
            have.add(q.id);
            pool.add(q);
          }
        } catch (_) {
          // Download fail হলেও pool-এর প্রশ্ন দিয়েই পরীক্ষা চলবে।
        } finally {
          if (mounted) setState(() => _downloadingChapter = false);
        }
        if (!mounted) return;
      }
      if (pool.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'প্রশ্ন load হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো, অথবা এই ক্লাস/বিষয়ে এখনো প্রশ্ন নেই',
                'No questions loaded — check internet and retry, or none exist yet'))));
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SelfTestScreen(
            title: _chapter.isEmpty
                ? '$_subject · Self Test'
                : '$_subject · $_chapter · Self Test',
            questions: pool,
            minutes: _minutes,
            negative: _negative,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'Self Test শুরু করা যায়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
                'Self Test could not start — check internet and retry'))));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String subsKey =
        '$_classNo|$_division|$_englishVersion|${Store.instance.dataVersion.value}';
    if (_subsKey != subsKey) {
      _subsKey = subsKey;
      _subsCache = subjectsForVersion(
          Store.instance.subjectsWithRemote(_classNo, _division),
          englishVersion: _englishVersion);
    }
    final List<String> subs = _subsCache;
    final String? subjectValue = safeDropdownValue(_subject, subs);
    if (subjectValue != null) _subject = subjectValue;
    final String chapsKey =
        '$_classNo|$_subject|${Store.instance.dataVersion.value}';
    if (_chapsKey != chapsKey) {
      _chapsKey = chapsKey;
      _chapsCache = Store.instance.chaptersWithRemote(_subject, _classNo);
    }
    final List<String> chapters = _chapsCache;
    Widget stepper(String label, IconData icon, int value, String unit,
        void Function(int) set,
        {required int min, required int max}) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: LayoutBuilder(builder: (context, c) {
            final labelW = Expanded(
                child: Text(label,
                    softWrap: true,
                    style:
                        TextStyle(fontWeight: FontWeight.w700, color: kInk)));
            final iconW = CircleAvatar(
                backgroundColor: kSoft, child: Icon(icon, color: kPrimary));
            // +/- আগের মতোই, সংখ্যায় tap করে numeric keyboard-এ
            // টাইপও করা যাবে, চেপে ধরে রাখলে বাড়তে/কমতে থাকবে।
            final stepW = NumericStepper(
              value: value,
              min: min,
              max: max,
              unit: unit,
              fontSize: 15,
              onChanged: (int v) => setState(() => set(v)),
            );
            return c.maxWidth < 430
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        Row(children: [
                          iconW,
                          const SizedBox(width: 12),
                          labelW
                        ]),
                        Align(alignment: Alignment.centerRight, child: stepW)
                      ])
                : Row(children: [
                    iconW,
                    const SizedBox(width: 12),
                    labelW,
                    stepW
                  ]);
          }),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: const Text('Self Test'),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
            children: <Widget>[
              if (_resume != null) ...<Widget>[
                Card(
                  color: kAmberSoft,
                  child: ListTile(
                    leading: Icon(Icons.timer, color: kPrimary),
                    title: Text(
                        tr('চলমান পরীক্ষা আছে', 'An exam is in progress'),
                        style: TextStyle(
                            fontWeight: FontWeight.w800, color: kInk)),
                    subtitle: Text(() {
                      final int endAt =
                          (_resume!['endAtMs'] as num?)?.toInt() ?? 0;
                      final int leftMs =
                          endAt - DateTime.now().millisecondsSinceEpoch;
                      if (leftMs <= 0) {
                        return tr(
                            'সময় শেষ হয়ে গেছে — ঢুকলেই auto-submit হয়ে ফল দেখাবে। নতুন পরীক্ষা শুরু করলে আগেরটা বাদ যাবে।',
                            'Time is over — opening it will auto-submit and show the result. Starting a new exam replaces it.');
                      }
                      final int leftMin = (leftMs / 60000).ceil();
                      return tr(
                          'বাকি সময় প্রায় ${numStr(leftMin)} মিনিট — app বন্ধ থাকলেও সময় চলেছে। নতুন পরীক্ষা শুরু করলে আগেরটা বাদ যাবে।',
                          'About $leftMin minutes left — time kept running while the app was closed. Starting a new exam replaces it.');
                    }()),
                    trailing: ElevatedButton(
                      onPressed: _openResume,
                      child: Text(tr('আবার ঢোকো', 'Resume')),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SectionTitle(tr('ক্লাস ও বিভাগ', 'Class and division')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final int c in classOptions)
                    ChoiceChip(
                      label: Text(classShortLabel(c)),
                      selected: _classNo == c,
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: _classNo == c ? kOnPrimary : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() {
                        _classNo = c;
                        _chapter = '';
                        _subChapter = '';
                      }),
                    ),
                ],
              ),
              if (_classNo > 8) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: divisions.map((String d) {
                    final bool on = _division == d;
                    return ChoiceChip(
                      avatar: Icon(divisionIcon(d),
                          size: 17, color: on ? kOnPrimary : kPrimary),
                      label: Text(divisionLabel(d)),
                      selected: on,
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(color: on ? kOnPrimary : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) {
                        setState(() => _division = d);
                        AuthController.instance.prefetchClass(_classNo, d);
                      },
                    );
                  }).toList(),
                ),
              ],
              SectionTitle(tr('বিষয় ও ধরন', 'Subject and type')),
              VersionMenu(
                englishVersion: _englishVersion,
                onChanged: (bool v) => setState(() {
                  _englishVersion = v;
                  _subject = versionCounterpart(_subject, englishVersion: v) ??
                      _subject;
                }),
              ),
              const SizedBox(height: 10),
              if (subjectValue == null)
                Text(tr('এই ক্লাস/বিভাগে এখনো বিষয় নেই',
                    'No subjects in this class/division yet'))
              else
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey<String>('self-subject-$_subject'),
                  initialValue: subjectValue,
                  decoration:
                      InputDecoration(labelText: tr('বিষয়', 'Subject')),
                  items: subs
                      .map((String s) =>
                          DropdownMenuItem<String>(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (String? v) => setState(() {
                    _subject = v ?? _subject;
                    _chapter = '';
                    _subChapter = '';
                  }),
                ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey<String>(
                    'self-chapter-$_classNo-$_subject-$_chapter'),
                initialValue: chapters.contains(_chapter) ? _chapter : '',
                decoration:
                    InputDecoration(labelText: tr('অধ্যায়', 'Chapter')),
                items: <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(
                      value: '', child: Text(tr('সব অধ্যায়', 'All chapters'))),
                  for (final String ch in chapters)
                    DropdownMenuItem<String>(
                        value: ch,
                        child: Text(Store.instance
                                .isChapterDownloaded(_classNo, _subject, ch)
                            ? '$ch ✓'
                            : ch)),
                ],
                onChanged: (String? v) => setState(() {
                  _chapter = v ?? '';
                  _subChapter = '';
                }),
              ),
              if (_chapter.isNotEmpty &&
                  Store.instance
                      .subChaptersFor(_classNo, _subject, _chapter)
                      .isNotEmpty)
                SubChapterChips(
                  options: Store.instance
                      .subChaptersFor(_classNo, _subject, _chapter),
                  selected: _subChapter,
                  onSelected: (String v) => setState(() => _subChapter = v),
                ),
              if (_chapter.isNotEmpty &&
                  !Store.instance
                      .isChapterDownloaded(_classNo, _subject, _chapter))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      tr('এই অধ্যায় download করা নেই — পরীক্ষা শুরু করলে আগে অধ্যায়টা download হয়ে তারপর খুলবে।',
                          'This chapter is not downloaded — starting will download it first, then open the test.'),
                      style: TextStyle(fontSize: 12, color: kMuted)),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ChoiceChip(
                    label: Text(tr('সব ধরন', 'All types')),
                    selected: _type.isEmpty,
                    selectedColor: kPrimary,
                    labelStyle:
                        TextStyle(color: _type.isEmpty ? kOnPrimary : kPrimary),
                    backgroundColor: kSurface,
                    side: BorderSide(color: kBorder),
                    onSelected: (_) => setState(() => _type = ''),
                  ),
                  // সৃজনশীল/CQ Self Test-এ নেই — শুধু MCQ + সংক্ষিপ্ত।
                  for (final String t in selfTestTypes)
                    ChoiceChip(
                      label: Text(typeLabel(t)),
                      selected: _type == t,
                      selectedColor: kPrimary,
                      labelStyle:
                          TextStyle(color: _type == t ? kOnPrimary : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() => _type = t),
                    ),
                ],
              ),
              SectionTitle(
                  tr('কোন উৎস থেকে প্রশ্ন', 'Which source to take from')),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final (String value, String bn, String en)
                      in autoSourceOptionsFor(_classNo, subject: _subject))
                    ChoiceChip(
                      label: Text(tr(bn, en)),
                      selected: _sources.contains(value) &&
                          !autoSourceChipDisabled(_classNo, value),
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: autoSourceChipDisabled(_classNo, value)
                              ? kMuted.withValues(alpha: 0.55)
                              : _sources.contains(value)
                                  ? kOnPrimary
                                  : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: autoSourceChipDisabled(_classNo, value)
                          ? null
                          : (_) => setState(() =>
                              _sources = toggleAutoSource(_sources, value)),
                    ),
                ],
              ),
              SectionTitle(tr('পরীক্ষার সেটিং', 'Exam settings')),
              stepper(tr('প্রশ্নের সংখ্যা', 'Number of questions'), Icons.quiz,
                  _count, '', (int v) {
                _count = v.clamp(1, 100);
                // Default সময় = প্রশ্নের সংখ্যা মিনিট; নিজে
                // বদলে থাকলে (manual) আর overwrite নয়।
                if (!_minutesManual) {
                  _minutes = selfTestDefaultMinutes(_count);
                }
              }, min: 1, max: 100),
              stepper(tr('সময়', 'Time'), Icons.timer, _minutes,
                  tr('মিনিট', 'minutes'), (int v) {
                _minutes = v.clamp(1, 300);
                _minutesManual = true;
              }, min: 1, max: 300),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                    tr('এখন load করা আছে ${numStr(_loadedCount)}টি — শুরু করলে database থেকে বাছা অনুযায়ী প্রশ্ন আসবে',
                        '$_loadedCount loaded now — starting loads matching questions from the database'),
                    style: TextStyle(color: kMuted)),
              ),
              SectionTitle(tr('Negative marks', 'Negative marks')),
              Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final double v in <double>[0, 0.25, 0.5])
                    ChoiceChip(
                      label: Text(v == 0
                          ? tr('কাটা নয়', 'None')
                          : tr('ভুলে ${v == 0.25 ? '০.২৫' : '০.৫'} কাটা',
                              '-$v per wrong')),
                      selected: _negative == v,
                      selectedColor: kPrimary,
                      labelStyle: TextStyle(
                          color: _negative == v ? kOnPrimary : kPrimary),
                      backgroundColor: kSurface,
                      side: BorderSide(color: kBorder),
                      onSelected: (_) => setState(() => _negative = v),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    tr('উত্তর বাদ দিলে কোনো নম্বর কাটা হবে না।',
                        'Skipping a question cuts no marks.'),
                    style: TextStyle(fontSize: 12, color: kMuted)),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _starting ? null : _start,
                icon: _starting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow),
                label: Text(_starting
                    ? tr(
                        _downloadingChapter
                            ? 'অধ্যায় download হচ্ছে…'
                            : 'প্রশ্ন load হচ্ছে…',
                        _downloadingChapter
                            ? 'Downloading chapter…'
                            : 'Loading questions…')
                    : tr('পরীক্ষা শুরু করো', 'Start exam')),
              ),
              if (_downloadingChapter)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: ValueListenableBuilder<(int, int)>(
                    valueListenable: AuthController.instance.packProgress,
                    builder: (BuildContext c, (int, int) pr, Widget? _) {
                      final int pct =
                          pr.$2 > 0 ? (pr.$1 * 100 ~/ pr.$2).clamp(0, 100) : 0;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          LinearProgressIndicator(
                              value: pr.$2 > 0 ? pct / 100 : null,
                              minHeight: 8),
                          const SizedBox(height: 6),
                          Text(
                            pr.$2 > 0
                                ? tr(
                                    'অধ্যায় download: ${numStr(pct)}% · ${numStr(pr.$1)}/${numStr(pr.$2)}টি প্রশ্ন',
                                    'Chapter download: $pct% · ${pr.$1}/${pr.$2} questions')
                                : tr('অধ্যায় download হচ্ছে…',
                                    'Downloading chapter…'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              if (Store.instance.selfTestHistory.isNotEmpty) ...<Widget>[
                SectionTitle(tr('আমার পরীক্ষার ইতিহাস', 'My exam history')),
                ...Store.instance.selfTestHistory.take(10).map(
                  (Map<String, dynamic> h) {
                    final List<dynamic> wrongIds =
                        (h['wrongIds'] as List<dynamic>?) ?? <dynamic>[];
                    final DateTime when = DateTime.fromMillisecondsSinceEpoch(
                        (h['at'] as num?)?.toInt() ?? 0);
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: kAmberSoft,
                          child: Icon(Icons.fact_check, color: kPrimary),
                        ),
                        title: Text('${h['title'] ?? 'Self Test'}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            '${when.day}/${when.month}/${when.year} · ${tr('score', 'score')} ${h['score']}/${h['known']} · ${tr('ভুল', 'wrong')} ${h['wrong']}'),
                        trailing: wrongIds.isEmpty
                            ? null
                            : TextButton(
                                onPressed: () {
                                  final List<Question> qs = wrongIds
                                      .map((dynamic id) => Store.instance
                                          .questionById(id.toString()))
                                      .whereType<Question>()
                                      .where((Question q) =>
                                          selfTestTypeAllowed(q.type))
                                      .toList();
                                  if (qs.isEmpty) return;
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => SelfTestScreen(
                                        title: tr('শুধু ভুলগুলো আবার',
                                            'Wrong ones again'),
                                        questions: qs,
                                        minutes:
                                            selfTestDefaultMinutes(qs.length),
                                        negative: _negative,
                                      ),
                                    ),
                                  );
                                },
                                child: Text(tr('ভুলগুলো আবার', 'Wrong again')),
                              ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Self Test পরীক্ষা — টাইমার, submit, উত্তর জানা থাকলে score।
/// শুধু MCQ + সংক্ষিপ্ত (Short); সৃজনশীল/CQ Self Test-এ নেই
/// (akter, ২০২৬-১২-২৩) — পুরনো history থেকে এলেও বাদ।
/// Short-এ মোবাইলে উত্তর লেখা যায়, submit-এর পর সঠিক উত্তর
/// দেখে নিজে ঠিক/ভুল mark করা যায় (self-mark)।
class SelfTestScreen extends StatefulWidget {
  const SelfTestScreen({
    super.key,
    required this.title,
    required this.questions,
    required this.minutes,
    this.negative = 0,
    this.endAtMs,
    this.restoredAnswers = const <String, int>{},
    this.restoredWritten = const <String, String>{},
  });
  final String title;
  final List<Question> questions;
  final int minutes;
  final double negative;

  /// চলমান পরীক্ষা resume হলে আগের শেষের সময় (epoch ms) —
  /// app বন্ধ থাকলেও সময় চলেছে, বাকিটাই পাওয়া যাবে।
  final int? endAtMs;
  final Map<String, int> restoredAnswers;
  final Map<String, String> restoredWritten;
  @override
  State<SelfTestScreen> createState() => _SelfTestScreenState();
}

class _SelfTestScreenState extends State<SelfTestScreen>
    with WidgetsBindingObserver {
  // CQ কোনোভাবেই পরীক্ষায় ঢুকবে না (পুরনো history-র ভুল
  // প্রশ্ন থেকেও নয়)।
  late final List<Question> _questions = widget.questions
      .where((Question q) => selfTestTypeAllowed(q.type))
      .toList();
  final Map<String, int> _answers = <String, int>{};
  // Short: মোবাইলে লেখা উত্তর + submit-এর পর নিজের mark
  // (true = ঠিক, false = ভুল; না থাকলে এখনো mark হয়নি)।
  final Map<String, TextEditingController> _written =
      <String, TextEditingController>{};
  final Map<String, bool> _selfMark = <String, bool>{};
  // সঠিক উত্তর cache: build-এ প্রতি কার্ডে আবার হিসাব নয়।
  late final Map<String, int?> _correct = <String, int?>{
    for (final Question q in _questions) q.id: correctOptionIndex(q),
  };
  // Timer শুধু এই notifier বদলায় — আগে প্রতি সেকেন্ডে
  // setState-এ পুরো প্রশ্নের তালিকা (সব MathText কার্ড)
  // rebuild/layout হতো, সেটাই Self Test আটকে যাওয়ার
  // (ANR) বড় কারণ (akter, ২০২৬-১২-২৩)। এখন শুধু ওপরের
  // সময়ের লেখাটা rebuild হয়।
  // শেষের সময় wall-clock ধরে: app background/বন্ধ থাকলেও
  // সময় চলতেই থাকে (akter, ২০২৬-১২-২৩)।
  late final int _endAtMs = widget.endAtMs ??
      DateTime.now().millisecondsSinceEpoch + widget.minutes * 60000;
  late final ValueNotifier<int> _secondsLeft =
      ValueNotifier<int>(_remainingSeconds());

  Timer? _timer;
  Timer? _persistTimer;
  // Session save-এ প্রশ্নের JSON একবারই বানানো — প্রতি tap-এ
  // আবার encode নয়।
  late final List<Map<String, dynamic>> _questionsJson =
      _questions.map((Question q) => q.toJson()).toList();
  // উদ্দীপক group display: header item + প্রশ্ন item, নম্বর
  // display ক্রমে (akter, ২০২৬-১২-২৫)।
  late final List<Object> _displayItems = groupStimulusItems(_questions);
  late final Map<String, String> _stemOverride = <String, String>{
    for (final Object item in _displayItems)
      if (item is StimulusMcqGroup)
        for (int k = 0; k < item.questions.length; k++)
          item.questions[k].id: item.questionTexts[k],
  };
  late final List<(StimulusMcqGroup?, Question?, int)> _flatItems =
      _buildFlatItems();

  List<(StimulusMcqGroup?, Question?, int)> _buildFlatItems() {
    final List<(StimulusMcqGroup?, Question?, int)> out =
        <(StimulusMcqGroup?, Question?, int)>[];
    int number = 1;
    for (final Object item in _displayItems) {
      if (item is StimulusMcqGroup) {
        out.add((item, null, number));
        for (final Question q in item.questions) {
          out.add((null, q, number));
          number++;
        }
      } else {
        out.add((null, item as Question, number));
        number++;
      }
    }
    return out;
  }

  bool _submitted = false;
  final int _resultAt = DateTime.now().millisecondsSinceEpoch;

  int _remainingSeconds() {
    final int ms = _endAtMs - DateTime.now().millisecondsSinceEpoch;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  TextEditingController _writtenFor(String id) =>
      _written.putIfAbsent(id, () => TextEditingController());

  /// চলমান পরীক্ষা save: প্রশ্ন + দেওয়া উত্তর + শেষের সময়।
  /// Submit হলে মুছে যায়; মাঝপথে বের হলে resume করা যাবে।
  void _persistSession() {
    if (_submitted) return;
    unawaited(() async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          selfTestSessionKey,
          jsonEncode(<String, dynamic>{
            'title': widget.title,
            'minutes': widget.minutes,
            'negative': widget.negative,
            'endAtMs': _endAtMs,
            'questions': _questionsJson,
            'answers': _answers,
            'written': <String, String>{
              for (final MapEntry<String, TextEditingController> e
                  in _written.entries)
                if (e.value.text.trim().isNotEmpty) e.key: e.value.text,
            },
          }),
        );
      } catch (_) {}
    }());
  }

  void _persistSoon() {
    // প্রতি tap-এ সঙ্গে সঙ্গে SharedPreferences লেখা নয় —
    // ওই file-এ MB-র cache-ও থাকে, প্রতি লেখায় পুরো file
    // rewrite হয়ে scroll/tap আটকে যেত (akter, ২০২৬-১২-২৫)।
    // শেষ tap-এর ৭০০ms পরে একবার; app background/বন্ধ হলে
    // lifecycle flush-এ তখনই লেখা হয়, উত্তর হারায় না।
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 700), _persistSession);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _persistTimer?.cancel();
      _persistSession();
    }
  }

  /// পরীক্ষা খোলার পর background-এ অল্প অল্প করে সব প্রশ্নের
  /// math parse cache-এ তোলা — scroll করে নতুন কার্ড এলে
  /// parse-এর জন্য আটকাবে না। প্রতি ধাপে yield, UI মুক্ত।
  Future<void> _warmQuestionMath() async {
    final TextStyle stemStyle = TextStyle(
      fontSize: 16.5,
      fontWeight: FontWeight.w600,
      color: kInk,
      height: 1.45,
    );
    final TextStyle optionStyle = TextStyle(fontSize: 13.5, color: kInk);
    for (final Object item in _displayItems) {
      if (item is StimulusMcqGroup) {
        warmMathText(context, item.stimulus, style: stemStyle);
      }
    }
    for (final Question q in _questions) {
      if (!mounted || _submitted) return;
      warmMathText(
          context,
          stripEmbeddedBoardTag(
              stripCqMarks(_stemOverride[q.id] ?? q.stem), q.classNo),
          style: stemStyle);
      for (final String opt in q.options) {
        warmMathText(context, opt, style: optionStyle);
      }
      await Future<void>.delayed(Duration.zero);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _answers.addAll(widget.restoredAnswers);
    widget.restoredWritten.forEach((String id, String text) {
      _writtenFor(id).text = text;
    });
    _persistSession();
    if (_remainingSeconds() <= 0) {
      // সময় পেরিয়ে গেছে (app বন্ধ থাকা অবস্থায়) — ঢুকলেই
      // auto-submit হয়ে ফল দেখাবে।
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _submit();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_warmQuestionMath());
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted || _submitted) return;
      _secondsLeft.value = _remainingSeconds();
      if (_secondsLeft.value <= 0) _submit();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_persistTimer?.isActive ?? false) {
      _persistTimer?.cancel();
      _persistSession();
    }
    _secondsLeft.dispose();
    for (final TextEditingController c in _written.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _isShort(Question q) => q.type == 'short' || q.options.isEmpty;

  int get _answered {
    int n = 0;
    for (final Question q in _questions) {
      if (_answers.containsKey(q.id) ||
          (_written[q.id]?.text.trim().isNotEmpty ?? false)) {
        n++;
      }
    }
    return n;
  }

  // (সঠিক, ভুল, জানা মোট): MCQ-তে সঠিক অপশন জানা থাকলে,
  // Short-এ নিজের mark থাকলে গোনা হয়।
  (int, int, int) get _score {
    int right = 0;
    int wrong = 0;
    int known = 0;
    for (final Question q in _questions) {
      if (_isShort(q)) {
        final bool? mark = _selfMark[q.id];
        if (mark == null) continue;
        known++;
        if (mark) {
          right++;
        } else {
          wrong++;
        }
        continue;
      }
      final int? c = _correct[q.id];
      if (c == null) continue;
      known++;
      if (_answers[q.id] == c) {
        right++;
      } else if (_answers.containsKey(q.id)) {
        wrong++;
      }
    }
    return (right, wrong, known);
  }

  double get _finalScore {
    final (int right, int wrong, int _) = _score;
    final double v = right - wrong * widget.negative;
    return v < 0 ? 0 : v;
  }

  String get _scoreText {
    final double v = _finalScore;
    return v == v.roundToDouble()
        ? numStr(v.round())
        : (isEn
            ? v.toStringAsFixed(2)
            : v
                .toStringAsFixed(2)
                .replaceAll('0', '০')
                .replaceAll('1', '১')
                .replaceAll('2', '২')
                .replaceAll('3', '৩')
                .replaceAll('4', '৪')
                .replaceAll('5', '৫')
                .replaceAll('6', '৬')
                .replaceAll('7', '৭')
                .replaceAll('8', '৮')
                .replaceAll('9', '৯'));
  }

  List<Question> get _wrongQuestions => _questions.where((Question q) {
        if (_isShort(q)) return _selfMark[q.id] == false;
        final int? c = _correct[q.id];
        return c != null && _answers.containsKey(q.id) && _answers[q.id] != c;
      }).toList();

  void _submit() {
    if (_submitted) return;
    _timer?.cancel();
    unawaited(clearSelfTestSession());
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    _saveResult();
  }

  /// ফল সেভ একবারে batch-এ: আগে প্রতি প্রশ্নে আলাদা
  /// per-question reaction save — প্রতিবার পুরো app rebuild (Store
  /// notify) + marks encode + disk লেখা, ৫০-১০০ বার একসঙ্গে
  /// হয়ে app পুরো আটকে যেত (ANR-এর মূল কারণ)। এখন একবার
  /// batch + একবার history। Short-এর self-mark পরে বদলালে
  /// আবার এই পথেই update হয় (history দ্বিগুণ নয়)।
  void _saveResult() {
    final Map<String, String> marks = <String, String>{};
    for (final Question q in _questions) {
      if (_isShort(q)) {
        final bool? mark = _selfMark[q.id];
        if (mark != null) marks[q.id] = mark ? 'got' : 'wrong';
        continue;
      }
      final int? c = _correct[q.id];
      if (c == null || !_answers.containsKey(q.id)) continue;
      marks[q.id] = _answers[q.id] == c ? 'got' : 'wrong';
    }
    if (marks.isNotEmpty) {
      Store.instance.setReactionsBatch(marks);
    }
    {
      final (int right, int wrong, int known) = _score;
      Store.instance.addSelfTestResult(<String, dynamic>{
        'title': widget.title,
        'at': _resultAt,
        'right': right,
        'wrong': wrong,
        'known': known,
        'score': _scoreText,
        'negative': widget.negative,
        'wrongIds': _wrongQuestions.map((Question q) => q.id).toList(),
      });
    }
  }

  void _markShort(Question q, bool ok) {
    setState(() => _selfMark[q.id] = ok);
    _saveResult();
  }

  String _clock(int seconds) {
    final int m = max(0, seconds) ~/ 60;
    final int s = max(0, seconds) % 60;
    return isEn
        ? '$m:${s.toString().padLeft(2, '0')}'
        : '${numStr(m)}:${bnNum(s).padLeft(2, '০')}';
  }

  @override
  Widget build(BuildContext context) {
    final (int right, int wrong, int known) = _score;
    return Scaffold(
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text(widget.title),
          actions: <Widget>[fontSizeTopButton()]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Column(
            children: <Widget>[
              // শুধু এই বারটা timer-এ rebuild হয়, তালিকা নয়।
              ValueListenableBuilder<int>(
                valueListenable: _secondsLeft,
                builder: (BuildContext context, int seconds, Widget? _) =>
                    Container(
                  margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: !_submitted && seconds < 60 ? kBad : kPrimary,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(_submitted ? Icons.fact_check : Icons.timer,
                          color: Colors.white),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _submitted
                              ? tr(
                                  'উত্তর দিয়েছ ${numStr(_answered)} / '
                                      '${numStr(_questions.length)}টি'
                                      '${known > 0 ? ' · সঠিক ${numStr(right)} · ভুল ${numStr(wrong)} · score $_scoreText/${numStr(known)}' : ''}',
                                  'Answered ${numStr(_answered)} / '
                                      '${numStr(_questions.length)}'
                                      '${known > 0 ? ' · Correct ${numStr(right)} · Wrong ${numStr(wrong)} · score $_scoreText/${numStr(known)}' : ''}')
                              : tr(
                                  'বাকি সময় ${_clock(seconds)} · উত্তর দিয়েছ '
                                      '${numStr(_answered)} / ${numStr(_questions.length)}টি',
                                  'Time left ${_clock(seconds)} · Answered '
                                      '${numStr(_answered)} / ${numStr(_questions.length)}'),
                          style: TextStyle(
                              color: kOnPrimary, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (!_submitted)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kAmber,
                            foregroundColor: kOnPrimary,
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: _submit,
                          child: const Text('Submit'),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  // সামনের কার্ড আগেই তৈরি থাকে — scroll-এর
                  // মাঝে হঠাৎ নতুন কার্ড বানাতে গিয়ে আটকায় না।
                  cacheExtent: 600,
                  itemCount: _flatItems.length,
                  itemBuilder: (BuildContext context, int i) {
                    final (
                      StimulusMcqGroup? group,
                      Question? qOrNull,
                      int number
                    ) = _flatItems[i];
                    if (group != null) {
                      return stimulusHeaderCard(<int>[
                        for (int k = 0; k < group.questions.length; k++)
                          number + k,
                      ], group.stimulus);
                    }
                    final Question q = qOrNull!;
                    final List<String> letters =
                        optionLettersForSubject(q.subject);
                    final int? correct = _correct[q.id];
                    return RepaintBoundary(
                      key: ValueKey<String>('selftest-${q.id}'),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              questionStemBlock(
                                  number,
                                  _stemOverride[q.id] == null
                                      ? q
                                      : q.copyWith(stem: _stemOverride[q.id]),
                                  TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w600,
                                    color: kInk,
                                    height: 1.45,
                                  )),
                              if (!_isShort(q)) ...<Widget>[
                                const SizedBox(height: 10),
                                // অপশনে tap: শুধু এই কার্ডের
                                // অপশনগুলোই rebuild, পুরো
                                // তালিকা নয় (ANR fix)।
                                StatefulBuilder(
                                  builder: (BuildContext context,
                                          StateSetter setLocal) =>
                                      Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: List<Widget>.generate(
                                        q.options.length, (int j) {
                                      final bool on = _answers[q.id] == j;
                                      final bool showCorrect =
                                          _submitted && correct == j;
                                      final bool showWrong = _submitted &&
                                          on &&
                                          correct != null &&
                                          correct != j;
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          // একবার অপশন বাছলেই lock —
                                          // আর বদলানো যাবে না (akter,
                                          // ২০২৬-১২-২৩), resume-এও
                                          // lock থাকবে।
                                          onTap: _submitted ||
                                                  _answers.containsKey(q.id)
                                              ? null
                                              : () {
                                                  _answers[q.id] = j;
                                                  setLocal(() {});
                                                  _persistSoon();
                                                },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 9),
                                            decoration: BoxDecoration(
                                              color: showCorrect
                                                  ? kGoodBg
                                                  : showWrong
                                                      ? kBadBg
                                                      : on
                                                          ? kAmberSoft
                                                          : kSoft,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: showCorrect
                                                    ? kGood
                                                    : showWrong
                                                        ? kBad
                                                        : on
                                                            ? kAmber
                                                            : kBorder,
                                                width:
                                                    on || showCorrect ? 2 : 1,
                                              ),
                                            ),
                                            child: Row(
                                              children: <Widget>[
                                                optionCircleLetter(
                                                    j < letters.length
                                                        ? letters[j]
                                                        : numStr(j + 1),
                                                    filled: on),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: MathText(
                                                    q.options[j],
                                                    style: TextStyle(
                                                        fontSize: 13.5,
                                                        color: kInk),
                                                  ),
                                                ),
                                                if (!_submitted && on)
                                                  Icon(Icons.lock,
                                                      size: 15, color: kMuted),
                                                if (showCorrect)
                                                  Icon(Icons.check_circle,
                                                      size: 17, color: kGood),
                                                if (showWrong)
                                                  Icon(Icons.cancel,
                                                      size: 17, color: kBad),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                ),
                              ] else ...<Widget>[
                                // সংক্ষিপ্ত: মোবাইলে উত্তর লেখা।
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _writtenFor(q.id),
                                  enabled: !_submitted,
                                  minLines: 2,
                                  maxLines: 6,
                                  keyboardType: TextInputType.multiline,
                                  textInputAction: TextInputAction.newline,
                                  decoration: InputDecoration(
                                    hintText: tr('তোমার উত্তর এখানে লেখো…',
                                        'Write your answer here…'),
                                    border: const OutlineInputBorder(),
                                    filled: true,
                                    fillColor: kSoft,
                                  ),
                                  // লিখলে পুরো তালিকা rebuild নয়;
                                  // লেখা session-এ save থাকে
                                  // (debounce), resume-এ ফিরবে।
                                  onChanged: (_) => _persistSoon(),
                                ),
                                if (_submitted) ...<Widget>[
                                  const SizedBox(height: 10),
                                  if (q.answer.isNotEmpty)
                                    MathText(
                                        '${tr('সঠিক উত্তর', 'Correct answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}',
                                        answerSteps: true,
                                        style: TextStyle(
                                            color: kInk,
                                            fontWeight: FontWeight.w700,
                                            height: 1.45))
                                  else
                                    Text(
                                        tr('এই প্রশ্নের সঠিক উত্তর এখনো যোগ হয়নি।',
                                            'The correct answer is not added yet.'),
                                        style: TextStyle(color: kMuted)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                            tr('তোমার উত্তর মিলেছে?',
                                                'Did your answer match?'),
                                            style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: kInk)),
                                      ),
                                      ChoiceChip(
                                        label: Text(tr('✓ ঠিক', '✓ Right')),
                                        selected: _selfMark[q.id] == true,
                                        selectedColor: kGood,
                                        labelStyle: TextStyle(
                                            color: _selfMark[q.id] == true
                                                ? kOnPrimary
                                                : kPrimary),
                                        onSelected: (_) => _markShort(q, true),
                                      ),
                                      const SizedBox(width: 6),
                                      ChoiceChip(
                                        label: Text(tr('✗ ভুল', '✗ Wrong')),
                                        selected: _selfMark[q.id] == false,
                                        selectedColor: kBad,
                                        labelStyle: TextStyle(
                                            color: _selfMark[q.id] == false
                                                ? kOnPrimary
                                                : kPrimary),
                                        onSelected: (_) => _markShort(q, false),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                              if (_submitted &&
                                  !_isShort(q) &&
                                  q.answer.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: MathText(
                                      '${tr('উত্তর', 'Answer')}: ${displayOptionAnswer(rearrangeOrderOnly(q.chapter, q.stem, q.answer), q.subject)}',
                                      answerSteps: true,
                                      style: TextStyle(
                                          color: kInk,
                                          fontWeight: FontWeight.w700,
                                          height: 1.45)),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_submitted)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    children: <Widget>[
                      if (_wrongQuestions.isNotEmpty) ...<Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                Navigator.of(context).pushReplacement(
                              MaterialPageRoute<void>(
                                builder: (_) => SelfTestScreen(
                                  title: tr(
                                      'শুধু ভুলগুলো আবার', 'Wrong ones again'),
                                  questions: _wrongQuestions,
                                  minutes: selfTestDefaultMinutes(
                                      _wrongQuestions.length),
                                  negative: widget.negative,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.replay),
                            label: Text(
                                tr('শুধু ভুলগুলো আবার', 'Wrong ones again')),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.check),
                          label: Text(tr('শেষ, ফিরে যাও', 'Done, go back')),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Live Exam (akter, ২০২৬-১২-২৩) ----
// শিক্ষক প্রশ্ন + সময় বেছে নিজে code ঠিক করে পরীক্ষা বানান;
// ছাত্র Live Exam-এ code দিয়ে পরীক্ষা দেয়। Link নেই, শুধু code।
// উত্তর server-এ থাকে (supabase/examelia-live-exam-run-once.sql
// একবার চালাতে হয়) — submit-এর আগে ছাত্র উত্তর পায় না।
// শুরু হলেই server-এ শেষের সময় ঠিক হয়ে যায়: app বন্ধ/
// background-এ গেলেও সময় চলতেই থাকে, ফিরলে বাকি সময়,
// পেরিয়ে গেলে auto-submit। MCQ একবার বাছলেই lock।

const String liveExamSessionKey = 'examelia_live_session_v1';
const String liveExamSessionDataKey = 'examelia_live_session_data_v1';

/// CQ খাতার ছবি upload সাময়িক বন্ধ (akter, ২০২৬-১২-২৫):
/// Live-এ CQ প্রশ্ন থাকবে, ছাত্র লিখিত উত্তর/note দেবে,
/// কিন্তু ছবি পাঠানোর UI দেখাবে না (slow/function কমাতে)।
/// আগে upload করা ছবি result-এ শিক্ষকের marking-এ আগের
/// মতোই দেখাবে — শুধু নতুন upload বন্ধ।
const bool liveCqImageUploadEnabled = false;

bool liveExamCodeValid(String code) =>
    RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{3,23}$').hasMatch(code.trim());

String liveExamNormalizeCode(String code) => code.trim().toLowerCase();

const String liveCqBucket = 'examelia-live-cq';

/// CQ খাতার ছবির path তালিকা student_answers-এর __images-এ
/// থাকে: {"__images":{"3":["<uid>/<code>/3/....jpg"]}}।
Map<int, List<String>> liveCqImagesOf(Map<String, dynamic> answers) {
  final Object? raw = answers['__images'];
  if (raw is! Map) return <int, List<String>>{};
  return <int, List<String>>{
    for (final MapEntry<dynamic, dynamic> e in raw.entries)
      if (int.tryParse('${e.key}') != null && e.value is List)
        int.parse('${e.key}'): (e.value as List<dynamic>)
            .map((dynamic v) => v.toString())
            .where((String v) => v.isNotEmpty)
            .toList(),
  };
}

final Map<String, Future<String?>> _liveCqUrlCache =
    <String, Future<String?>>{};

Future<String?> liveCqSignedUrl(String path) {
  // rebuild-এ বারবার signed-url network call নয় (hang fix)।
  return _liveCqUrlCache.putIfAbsent(path, () async {
    try {
      return await Supabase.instance.client.storage
          .from(liveCqBucket)
          .createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  });
}

Widget liveCqThumb(String path, {Uint8List? bytes, double size = 92}) {
  Widget img(ImageProvider provider) => InkWell(
        onTap: () {},
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image(
              image: ResizeImage(provider, width: (size * 3).round()),
              width: size,
              height: size,
              fit: BoxFit.cover),
        ),
      );
  if (bytes != null) return img(MemoryImage(bytes));
  return FutureBuilder<String?>(
    future: liveCqSignedUrl(path),
    builder: (BuildContext context, AsyncSnapshot<String?> snap) {
      if (snap.data == null) {
        return Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: kSoft, borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.image_outlined, color: kMuted));
      }
      return img(NetworkImage(snap.data!));
    },
  );
}

/// নম্বর দেখানো: ৮.৭৫-এর মতো ভগ্নাংশও বাংলায়।
String liveScoreStr(double score) {
  final String text = score == score.roundToDouble()
      ? '${score.toInt()}'
      : score
          .toStringAsFixed(2)
          .replaceAll(RegExp(r'0+$'), '')
          .replaceAll(RegExp(r'\.$'), '');
  if (isEn) return text;
  const String bn = '০১২৩৪৫৬৭৮৯';
  return text.split('').map((String c) {
    final int? d = int.tryParse(c);
    return d == null ? (c == '.' ? '.' : c) : bn[d];
  }).join();
}

String liveExamSuggestCode() {
  const String chars = 'abcdefghjkmnpqrstuvwxyz23456789';
  final Random rng = Random.secure();
  return List<String>.generate(8, (_) => chars[rng.nextInt(chars.length)])
      .join();
}

String _liveMyName() {
  final UserProfile? p = AuthController.instance.profile;
  final String name = (p?.name ?? '').trim();
  if (name.isNotEmpty) return name;
  final String username = (p?.username ?? '').trim();
  if (username.isNotEmpty) return username;
  return (AuthController.instance.user?.email ?? '').trim();
}

/// বানানো পরীক্ষার code আবার দেখা + copy (akter, ২০২৬-১২-২৫):
/// code ভুলে গেলেও/আগে copy না করলেও হারাবে না।
Widget liveCodeCopyButton(BuildContext context, String code) {
  return IconButton(
    tooltip: tr('Code copy করো', 'Copy code'),
    icon: Icon(Icons.copy, size: 20, color: kPrimary),
    onPressed: () async {
      await Clipboard.setData(ClipboardData(text: code));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text(tr('Code copy হয়েছে: $code', 'Code copied: $code'))));
      }
    },
  );
}

/// CQ ছবি storage থেকে সরানো (path তালিকা server দেয়)।
Future<void> _liveRemovePhotos(List<dynamic> paths,
    {String bucket = liveCqBucket}) async {
  final List<String> names = <String>[
    for (final dynamic p in paths)
      if (p.toString().isNotEmpty) p.toString(),
  ];
  if (names.isEmpty || !supabaseConfigured) return;
  try {
    await Supabase.instance.client.storage.from(bucket).remove(names);
  } catch (_) {
    // ছবি থেকে গেলেও পরীক্ষা মুছে যাবে; orphan পরে cleanup-এ যাবে।
  }
}

/// ১৫ দিনের পুরনো পরীক্ষা auto-delete (akter)। Live Exam খুললেই
/// background-এ চলে; SQL চালানো না থাকলে চুপচাপ বাদ — লাল
/// লেখা flash হবে না।
Future<void> _liveCleanupExpired() async {
  try {
    final dynamic res = await _liveRpc(
        'examelia_live_cleanup_expired', null, const Duration(seconds: 4));
    if (res is Map && res['photo_paths'] is List) {
      await _liveRemovePhotos(res['photo_paths'] as List<dynamic>);
    }
    if (res is Map && res['snapshot_paths'] is List) {
      await _liveRemovePhotos(res['snapshot_paths'] as List<dynamic>,
          bucket: 'examelia-live-exams');
    }
  } catch (_) {}
}

/// শিক্ষকের নিজের পরীক্ষা delete: আগে CQ ছবি, তারপর database
/// থেকে পরীক্ষা+attempt সঙ্গে সঙ্গে মুছে যায়।
Future<void> _liveDeleteExam(String code) async {
  try {
    final dynamic paths =
        await _liveRpc('examelia_live_exam_photo_paths', <String, dynamic>{
      'p_code': code,
    });
    if (paths is List) await _liveRemovePhotos(paths);
  } catch (_) {}
  await _liveRpc('examelia_live_delete_exam', <String, dynamic>{
    'p_code': code,
  });
  // নতুন পরীক্ষার file-storage snapshot থাকলে সরাও (best effort)।
  final String? uid = AuthController.instance.user?.id;
  if (uid != null) {
    await _liveRemovePhotos(<dynamic>['$uid/$code.json'],
        bucket: 'examelia-live-exams');
  }
}

class _LiveSetupException implements Exception {}

Future<dynamic> _liveRpc(String name,
    [Map<String, dynamic>? params,
    Duration timeout = const Duration(seconds: 20)]) async {
  if (!supabaseConfigured || AuthController.instance.user == null) {
    throw _LiveSetupException();
  }
  try {
    return await Supabase.instance.client
        .rpc<dynamic>(name, params: params)
        .timeout(timeout);
  } catch (e) {
    final String msg = e.toString();
    if (msg.contains('examelia_live') &&
        (msg.contains('PGRST202') ||
            msg.contains('42883') ||
            msg.contains('42P01') ||
            msg.contains('does not exist') ||
            msg.contains('Could not find'))) {
      throw _LiveSetupException();
    }
    rethrow;
  }
}

/// তালিকা load-এর জন্য ধৈর্যশীল RPC (akter, ২০২৬-১২-২৫): screen খোলার
/// মুহূর্তে session তৈরি না থাকলে _liveRpc সঙ্গে সঙ্গে setup error
/// ছুড়ত, লাল লেখা flash হয়ে তারপর পরীক্ষা আসত — ছাত্র/শিক্ষক
/// বিভ্রান্ত হতো। এখন user আসা পর্যন্ত অল্প অপেক্ষা, setup error
/// এলে একবার retry; এর মধ্যে UI শুধু loading দেখায়।
Future<dynamic> _liveRpcPatient(String name,
    [Map<String, dynamic>? params]) async {
  for (int i = 0;
      i < 20 && supabaseConfigured && AuthController.instance.user == null;
      i++) {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  try {
    return await _liveRpc(name, params);
  } on _LiveSetupException {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    return _liveRpc(name, params);
  }
}

String _liveErrorText(Object e) {
  if (e is _LiveSetupException) {
    return tr(
        'Live Exam এখনো চালু হয়নি। Supabase-এ supabase/examelia-live-exam-run-once.sql ফাইলটা একবার চালাতে হবে।',
        'Live Exam is not set up yet. Run supabase/examelia-live-exam-run-once.sql once in Supabase.');
  }
  final String msg = e.toString();
  if (msg.contains('code_taken')) {
    return tr('এই code আগেই কেউ ব্যবহার করেছে — অন্য code দাও।',
        'This code is already taken — choose another code.');
  }
  if (msg.contains('bad_code')) {
    return tr('Code ঠিক নয়: ৪–২৪ অক্ষর, ইংরেজি অক্ষর/সংখ্যা/-/_ ব্যবহার করো।',
        'Invalid code: 4–24 characters, letters/digits/-/_ only.');
  }
  if (msg.contains('not_signed_in')) {
    return tr('আগে login করো।', 'Please log in first.');
  }
  return tr('ইন্টারনেট/server সমস্যা — আবার চেষ্টা করো।',
      'Internet/server problem — please try again.');
}

Future<Map<String, dynamic>?> _loadLiveSession() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(liveExamSessionKey);
    if (raw == null || raw.isEmpty) return null;
    final dynamic decoded = jsonDecode(raw);
    if (decoded is Map) {
      final Map<String, dynamic> out = Map<String, dynamic>.from(decoded);
      // Exam data আলাদা key-তে একবারই save হয় (প্রতি tap-এর
      // persist-এ পুরো exam আবার লেখা নয়); পুরনো payload-এ
      // data ভেতরেই থাকলে সেটাই চলবে।
      if (out['data'] == null) {
        final String? dataRaw = prefs.getString(liveExamSessionDataKey);
        if (dataRaw != null && dataRaw.isNotEmpty) {
          final dynamic data = jsonDecode(dataRaw);
          if (data is Map) out['data'] = Map<String, dynamic>.from(data);
        }
      }
      return out;
    }
  } catch (_) {}
  return null;
}

Future<void> _clearLiveSession() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(liveExamSessionKey);
    await prefs.remove(liveExamSessionDataKey);
  } catch (_) {}
}

class LiveExamHomeScreen extends StatefulWidget {
  const LiveExamHomeScreen({super.key});
  @override
  State<LiveExamHomeScreen> createState() => _LiveExamHomeScreenState();
}

class _LiveExamHomeScreenState extends State<LiveExamHomeScreen> {
  Map<String, dynamic>? _session;
  List<dynamic> _myExams = <dynamic>[];
  List<dynamic> _myResults = <dynamic>[];
  bool _loadingLists = true;
  String? _listError;
  bool _selectMode = false;
  final Set<String> _selectedCodes = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _loadGen = 0;

  Future<void> _load() async {
    final int gen = ++_loadGen;
    // Load চলাকালীন আগের লাল error নয় — শুধু loading (akter)।
    if (mounted) {
      setState(() {
        _loadingLists = true;
        _listError = null;
      });
    }
    final Map<String, dynamic>? session = await _loadLiveSession();
    if (mounted && gen == _loadGen) setState(() => _session = session);
    // Cleanup তালিকার পথে বাধা নয়: parallel চলে, সর্বোচ্চ ৪s।
    unawaited(_liveCleanupExpired());
    // দুটো তালিকা আলাদা: একটা fail হলে অন্যটা তবু আসবে,
    // লাল setup লেখা শুধু দুটোই fail + তালিকা খালি হলে।
    List<dynamic>? exams;
    List<dynamic>? results;
    Object? error;
    await Future.wait<void>(<Future<void>>[
      () async {
        try {
          final dynamic r = await _liveRpcPatient('examelia_live_my_exams');
          exams = r is List ? r : <dynamic>[];
        } catch (e) {
          error ??= e;
        }
      }(),
      () async {
        try {
          final dynamic r = await _liveRpcPatient('examelia_live_my_results');
          results = r is List ? r : <dynamic>[];
        } catch (e) {
          error ??= e;
        }
      }(),
    ]);
    if (!mounted || gen != _loadGen) return;
    setState(() {
      if (exams != null) _myExams = exams!;
      if (results != null) _myResults = results!;
      _loadingLists = false;
      _listError = (exams == null &&
              results == null &&
              _myExams.isEmpty &&
              _myResults.isEmpty &&
              error != null)
          ? _liveErrorText(error!)
          : null;
    });
  }

  Future<void> _openCode(String code) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LiveExamTakeScreen(code: code),
    ));
    if (mounted) _load();
  }

  Future<void> _renameExam(String code, String current) async {
    final TextEditingController ctrl = TextEditingController(text: current);
    final String? title = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(tr('পরীক্ষার নাম বদলাও', 'Edit exam name')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 120,
          decoration: InputDecoration(labelText: tr('নতুন নাম', 'New name')),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('বাতিল', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(ctrl.text.trim()),
            child: Text(tr('সেভ করো', 'Save')),
          ),
        ],
      ),
    );
    if (title == null || title.isEmpty || !mounted) return;
    try {
      await _liveRpc('examelia_live_rename', <String, dynamic>{
        'p_code': code,
        'p_title': title,
      });
      if (mounted) _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_liveErrorText(e))));
      }
    }
  }

  Future<void> _deleteExam(String code, String title) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(tr('পরীক্ষা মুছে ফেলবে?', 'Delete this exam?')),
        content: Text(tr(
            '"$title" (Code: $code) database থেকে সঙ্গে সঙ্গে মুছে যাবে — ছাত্রদের attempt ও CQ ছবিসহ। ফেরত আনা যাবে না।',
            '"$title" (Code: $code) will be deleted from the database immediately, with student attempts and CQ photos. This cannot be undone.')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('না', 'No')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kBad),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('মুছে ফেলো', 'Delete')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await _liveDeleteExam(code);
      _selectedCodes.remove(code);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('পরীক্ষা মুছে গেছে।', 'Exam deleted.'))));
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_liveErrorText(e))));
      }
    }
  }

  /// Select করা পরীক্ষাগুলো একসাথে delete (akter, ২০২৬-১২-২৫)।
  Future<void> _deleteSelected() async {
    final List<String> codes = _selectedCodes.toList();
    if (codes.isEmpty) return;
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(tr('${numStr(codes.length)}টি পরীক্ষা মুছে ফেলবে?',
            'Delete ${codes.length} exams?')),
        content: Text(tr(
            'Select করা পরীক্ষাগুলো database থেকে সঙ্গে সঙ্গে মুছে যাবে — attempt ও CQ ছবিসহ। ফেরত আনা যাবে না।',
            'Selected exams will be deleted from the database immediately, with attempts and CQ photos. This cannot be undone.')),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr('না', 'No')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kBad),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('মুছে ফেলো', 'Delete')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    int done = 0;
    for (final String code in codes) {
      try {
        await _liveDeleteExam(code);
        done++;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _selectedCodes.clear();
      _selectMode = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr(
            '${numStr(done)}টি পরীক্ষা মুছে গেছে।', '$done exams deleted.'))));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    Widget bigCard(IconData icon, String title, String sub, Color color,
        VoidCallback onTap) {
      return Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(icon, color: color),
          ),
          title: Text(title,
              style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
          subtitle: Text(sub),
          trailing: Icon(Icons.chevron_right, color: kMuted),
          onTap: onTap,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
          title: const Text('Live Exam'),
          actions: <Widget>[fontSizeTopButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (_session != null) ...<Widget>[
            Card(
              color: kAmberSoft,
              child: ListTile(
                leading: Icon(Icons.timer, color: kPrimary),
                title: Text(
                    tr('চলমান Live Exam আছে', 'A Live Exam is in progress'),
                    style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                subtitle: Text(tr(
                    'Code: ${_session!['code']} — app বন্ধ থাকলেও সময় চলেছে, বাকি সময়টাই পাবে।',
                    'Code: ${_session!['code']} — time kept running while the app was closed.')),
                trailing: ElevatedButton(
                  onPressed: () => _openCode(_session!['code'].toString()),
                  child: Text(tr('আবার ঢোকো', 'Resume')),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          bigCard(
            Icons.assignment_add,
            tr('পরীক্ষা বানাও', 'Create exam'),
            tr('প্রশ্ন ও সময় বেছে নিজে code ঠিক করো, ছাত্রদের code-টা দাও।',
                'Choose questions and time, set your own code, give the code to students.'),
            kPrimary,
            () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const LiveExamCreateScreen(),
              ));
              if (mounted) _load();
            },
          ),
          const SizedBox(height: 10),
          bigCard(
            Icons.play_circle_outline,
            tr('পরীক্ষা দাও', 'Take exam'),
            tr('শিক্ষকের দেওয়া code লিখে পরীক্ষা শুরু করো।',
                'Enter the code your teacher gave you.'),
            kGood,
            () => _openCode(''),
          ),
          if (_loadingLists) ...<Widget>[
            const SizedBox(height: 20),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 10),
            Center(
              child: Text(tr('পরীক্ষাগুলো আসছে…', 'Loading exams…'),
                  style: TextStyle(color: kMuted)),
            ),
          ] else if (_listError != null &&
              _myExams.isEmpty &&
              _myResults.isEmpty) ...<Widget>[
            const SizedBox(height: 14),
            Text(_listError!, style: TextStyle(color: kBad)),
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: Text(tr('আবার চেষ্টা করো', 'Retry')),
            ),
          ],
          if (_myExams.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                    child: SectionTitle(
                        tr('আমার বানানো পরীক্ষা', 'Exams I created'))),
                if (_selectMode && _selectedCodes.isNotEmpty)
                  TextButton.icon(
                    onPressed: _deleteSelected,
                    icon: Icon(Icons.delete, color: kBad, size: 18),
                    label: Text(
                        tr('Select করা মুছো (${numStr(_selectedCodes.length)})',
                            'Delete selected (${_selectedCodes.length})'),
                        style: TextStyle(color: kBad)),
                  ),
                TextButton(
                  onPressed: () => setState(() {
                    _selectMode = !_selectMode;
                    if (!_selectMode) _selectedCodes.clear();
                  }),
                  child: Text(_selectMode
                      ? tr('বাতিল', 'Cancel')
                      : tr('Select করো', 'Select')),
                ),
              ],
            ),
            for (final dynamic raw in _myExams)
              if (raw is Map)
                Card(
                  child: ListTile(
                    leading: _selectMode
                        ? Checkbox(
                            value:
                                _selectedCodes.contains(raw['code'].toString()),
                            onChanged: (_) => setState(() {
                              final String c = raw['code'].toString();
                              if (!_selectedCodes.remove(c)) {
                                _selectedCodes.add(c);
                              }
                            }),
                          )
                        : null,
                    title: Text(
                        (raw['title'] ?? '').toString().isEmpty
                            ? 'Live Exam'
                            : raw['title'].toString(),
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: kInk)),
                    subtitle: Text(() {
                      final String base = tr(
                          'Code: ${raw['code']} · ${numStr((raw['total'] as num?)?.toInt() ?? 0)}টি প্রশ্ন · ${numStr((raw['submitted'] as num?)?.toInt() ?? 0)}জন জমা দিয়েছে',
                          'Code: ${raw['code']} · ${raw['total']} questions · ${raw['submitted']} submitted');
                      if (raw['managed'] != true) return base;
                      final DateTime? created =
                          DateTime.tryParse('${raw['created_at']}');
                      if (created == null) return base;
                      final int left =
                          15 - DateTime.now().difference(created).inDays;
                      return '$base · ${tr('${numStr(left < 0 ? 0 : left)} দিন পর auto-delete', 'auto-deletes in ${left < 0 ? 0 : left} days')}';
                    }()),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        liveCodeCopyButton(context, raw['code'].toString()),
                        PopupMenuButton<String>(
                          icon: Icon(Icons.more_vert, color: kMuted),
                          onSelected: (String v) {
                            final String code = raw['code'].toString();
                            final String title =
                                (raw['title'] ?? '').toString();
                            if (v == 'rename') _renameExam(code, title);
                            if (v == 'delete') {
                              _deleteExam(
                                  code, title.isEmpty ? 'Live Exam' : title);
                            }
                          },
                          itemBuilder: (BuildContext context) =>
                              <PopupMenuEntry<String>>[
                            // নাম edit শুধু নতুন পরীক্ষায় (akter);
                            // আগের পরীক্ষায় শুধু delete option।
                            if (raw['managed'] == true)
                              PopupMenuItem<String>(
                                value: 'rename',
                                child: Text(tr('নাম বদলাও', 'Edit name')),
                              ),
                            PopupMenuItem<String>(
                              value: 'delete',
                              child: Text(tr('মুছে ফেলো', 'Delete'),
                                  style: TextStyle(color: kBad)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    onLongPress: () => setState(() {
                      _selectMode = true;
                      _selectedCodes.add(raw['code'].toString());
                    }),
                    onTap: _selectMode
                        ? () => setState(() {
                              final String c = raw['code'].toString();
                              if (!_selectedCodes.remove(c)) {
                                _selectedCodes.add(c);
                              }
                            })
                        : () async {
                            await Navigator.of(context)
                                .push(MaterialPageRoute<void>(
                              builder: (_) => LiveExamResultsScreen(
                                  code: raw['code'].toString()),
                            ));
                            if (mounted) _load();
                          },
                  ),
                ),
          ],
          if (_myResults.isNotEmpty) ...<Widget>[
            SectionTitle(tr('আমার ফলাফল', 'My results')),
            for (final dynamic raw in _myResults)
              if (raw is Map)
                Card(
                  child: ListTile(
                    title: Text(
                        (raw['title'] ?? '').toString().isEmpty
                            ? 'Live Exam'
                            : raw['title'].toString(),
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: kInk)),
                    subtitle: Text(raw['submitted_at'] == null
                        ? tr('Code: ${raw['code']} · চলমান/জমা হয়নি',
                            'Code: ${raw['code']} · not submitted yet')
                        : tr(
                            'Code: ${raw['code']} · নম্বর ${liveScoreStr((raw['score'] as num?)?.toDouble() ?? 0)}/${numStr((raw['total'] as num?)?.toInt() ?? 0)}',
                            'Code: ${raw['code']} · score ${raw['score']}/${raw['total']}')),
                    trailing: Icon(Icons.chevron_right, color: kMuted),
                    onTap: () => _openCode(raw['code'].toString()),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class LiveExamCreateScreen extends StatefulWidget {
  const LiveExamCreateScreen({super.key});
  @override
  State<LiveExamCreateScreen> createState() => _LiveExamCreateScreenState();
}

class _LiveExamCreateScreenState extends State<LiveExamCreateScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _code = TextEditingController();
  String _source = 'set'; // set | selected | auto
  List<Question> _autoQuestions = <Question>[];
  QuestionSet? _set;
  int _minutes = 10;
  bool _minutesManual = false;
  double _negative = 0;
  bool _busy = false;
  String? _codeState; // ok | taken | bad

  List<Question> get _selectedQuestions => <Question>[
        for (final String id in Store.instance
            .selectedIdsForScopeKey(Store.instance.activeSelectionScope()))
          if (Store.instance.questionById(id) != null)
            Store.instance.questionById(id)!,
      ];

  List<Question> get _questions {
    // Passage block Live প্রশ্ন নয় — শুধু প্রশ্নপত্রের অংশ।
    final List<Question> raw = _source == 'auto'
        ? _autoQuestions
        : _source == 'selected'
            ? _selectedQuestions
            : (_set == null
                ? <Question>[]
                : Store.instance.questionsOfSet(_set!));
    return raw.where((Question q) => q.type != 'passage').toList();
  }

  @override
  void initState() {
    super.initState();
    final List<QuestionSet> sets = Store.instance.sets;
    if (sets.isNotEmpty) {
      _set = sets.first;
      _title.text = sets.first.name;
      _minutes = _questions.length.clamp(1, 600);
    }
    if (_selectedQuestions.isNotEmpty && sets.isEmpty) {
      _source = 'selected';
      _minutes = _questions.length.clamp(1, 600);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _code.dispose();
    super.dispose();
  }

  void _syncMinutes() {
    if (!_minutesManual) {
      _minutes = _questions.length.clamp(1, 600);
    }
  }

  Future<void> _pickAuto() async {
    final List<Question>? picked =
        await Navigator.of(context).push<List<Question>>(
      MaterialPageRoute<List<Question>>(
        builder: (_) => const AutoQuestionScreen(pickForExam: true),
      ),
    );
    if (!mounted || picked == null || picked.isEmpty) return;
    setState(() {
      _autoQuestions = picked;
      _source = 'auto';
      if (_title.text.trim().isEmpty) {
        _title.text = '${picked.first.subject} ${tr('পরীক্ষা', 'exam')}';
      }
      _syncMinutes();
    });
  }

  Future<void> _checkCode() async {
    final String code = liveExamNormalizeCode(_code.text);
    if (!liveExamCodeValid(code)) {
      setState(() => _codeState = 'bad');
      return;
    }
    try {
      final dynamic res = await _liveRpc(
          'examelia_live_code_available', <String, dynamic>{'p_code': code});
      if (mounted) {
        setState(() => _codeState = res == true ? 'ok' : 'taken');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_liveErrorText(e))));
      }
    }
  }

  Future<void> _create() async {
    final List<Question> qs = _questions;
    final String code = liveExamNormalizeCode(_code.text);
    if (qs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('আগে প্রশ্ন বেছে নাও (সেট বা সিলেক্ট করা প্রশ্ন)।',
              'Choose questions first (a set or selected questions).'))));
      return;
    }
    if (qs.length > 300) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'এক পরীক্ষায় সর্বোচ্চ ৩০০টি প্রশ্ন — এখন ${numStr(qs.length)}টি আছে।',
              'At most 300 questions per exam — this has ${qs.length}.'))));
      return;
    }
    if (!liveExamCodeValid(code)) {
      setState(() => _codeState = 'bad');
      return;
    }
    setState(() => _busy = true);
    try {
      final List<Map<String, dynamic>> questions = <Map<String, dynamic>>[
        for (int i = 0; i < qs.length; i++)
          <String, dynamic>{
            'i': i,
            'type': qs[i].type,
            'stem': qs[i].stem,
            'options': qs[i].options,
          },
      ];
      final List<Map<String, dynamic>> answers = <Map<String, dynamic>>[
        for (int i = 0; i < qs.length; i++)
          <String, dynamic>{
            'i': i,
            'answer': qs[i].answer,
            'correct_index':
                qs[i].type == 'mcq' ? correctOptionIndex(qs[i]) : -1,
          },
      ];
      await _liveRpc('examelia_live_create', <String, dynamic>{
        'p_code': code,
        'p_title': _title.text.trim(),
        'p_minutes': _minutes,
        'p_negative': _negative,
        'p_questions': questions,
        'p_answers': answers,
        'p_tutor_name': _liveMyName(),
      });
      // নতুন পরীক্ষার প্রশ্ন snapshot private file storage-এও
      // (উত্তর নয়)। Fail হলেও পরীক্ষা তৈরি থাকবে — database
      // snapshot-ই মূল ভরসা (akter-এর safeguard)।
      try {
        final String? uid = AuthController.instance.user?.id;
        if (uid != null && supabaseConfigured) {
          await Supabase.instance.client.storage
              .from('examelia-live-exams')
              .uploadBinary(
                '$uid/$code.json',
                Uint8List.fromList(utf8.encode(jsonEncode(<String, dynamic>{
                  'code': code,
                  'title': _title.text.trim(),
                  'questions': questions,
                }))),
                fileOptions: const FileOptions(contentType: 'application/json'),
              );
        }
      } catch (_) {}
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: Text(tr('পরীক্ষা তৈরি হয়েছে', 'Exam created')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(tr('ছাত্রদের এই code-টা দাও:', 'Give students this code:')),
              const SizedBox(height: 10),
              SelectableText(code,
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: kPrimary)),
              const SizedBox(height: 6),
              Text(tr(
                  '${numStr(qs.length)}টি প্রশ্ন · ${numStr(_minutes)} মিনিট',
                  '${qs.length} questions · $_minutes minutes')),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              child: Text(tr('Code কপি করো', 'Copy code')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr('ঠিক আছে', 'OK')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          if (e.toString().contains('code_taken')) _codeState = 'taken';
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_liveErrorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<QuestionSet> sets = Store.instance.sets;
    final int count = _questions.length;
    return Scaffold(
      appBar: AppBar(
          title: Text(tr('পরীক্ষা বানাও', 'Create exam')),
          actions: <Widget>[fontSizeTopButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          SectionTitle(tr('প্রশ্ন কোথা থেকে', 'Questions from')),
          Wrap(
            spacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: Text(tr('সেভ করা সেট', 'Saved set')),
                selected: _source == 'set',
                onSelected: sets.isEmpty
                    ? null
                    : (_) => setState(() {
                          _source = 'set';
                          _syncMinutes();
                        }),
              ),
              ChoiceChip(
                label: Text(tr(
                    'সিলেক্ট করা প্রশ্ন (${numStr(_selectedQuestions.length)})',
                    'Selected questions (${_selectedQuestions.length})')),
                selected: _source == 'selected',
                onSelected: _selectedQuestions.isEmpty
                    ? null
                    : (_) => setState(() {
                          _source = 'selected';
                          _syncMinutes();
                        }),
              ),
              ChoiceChip(
                label: Text(tr(
                    'Auto প্রশ্ন${_autoQuestions.isEmpty ? '' : ' (${numStr(_autoQuestions.length)})'}',
                    'Auto questions${_autoQuestions.isEmpty ? '' : ' (${_autoQuestions.length})'}')),
                selected: _source == 'auto',
                onSelected: (_) {
                  if (_autoQuestions.isEmpty) {
                    _pickAuto();
                  } else {
                    setState(() {
                      _source = 'auto';
                      _syncMinutes();
                    });
                  }
                },
              ),
            ],
          ),
          if (_source == 'auto') ...<Widget>[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickAuto,
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(_autoQuestions.isEmpty
                        ? tr('Auto প্রশ্ন বানাও', 'Make auto questions')
                        : tr('আবার Auto বানাও', 'Remake auto questions')),
                  ),
                ),
                if (_autoQuestions.isNotEmpty)
                  IconButton(
                    tooltip: tr('Auto প্রশ্ন মুছো', 'Clear auto questions'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() {
                      _autoQuestions = <Question>[];
                      _syncMinutes();
                    }),
                  ),
              ],
            ),
            if (_autoQuestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '${_autoQuestions.first.subject} · ${classLabel(_autoQuestions.first.classNo)}',
                    style: TextStyle(color: kMuted, fontSize: 12.5)),
              ),
          ],
          if (_source == 'set' && sets.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            DropdownButtonFormField<QuestionSet>(
              initialValue: _set,
              decoration:
                  InputDecoration(labelText: tr('সেট বেছে নাও', 'Choose set')),
              items: <DropdownMenuItem<QuestionSet>>[
                for (final QuestionSet set in sets)
                  DropdownMenuItem<QuestionSet>(
                      value: set, child: Text(set.name)),
              ],
              onChanged: (QuestionSet? set) => setState(() {
                _set = set;
                if (set != null && _title.text.trim().isEmpty) {
                  _title.text = set.name;
                }
                _syncMinutes();
              }),
            ),
          ],
          if (sets.isEmpty && _selectedQuestions.isEmpty && _source != 'auto')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(tr(
                  'এখনো কোনো সেট/সিলেক্ট করা প্রশ্ন নেই। আগে “প্রশ্ন বানানো” থেকে প্রশ্ন সিলেক্ট করে সেট সেভ করো, তারপর এখানে এসো।',
                  'No saved set or selected questions yet. Select questions in Make questions and save a set first.')),
            ),
          const SizedBox(height: 8),
          Text(tr('মোট ${numStr(count)}টি প্রশ্ন', '$count questions in total'),
              style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
          SectionTitle(tr('পরীক্ষার নাম', 'Exam title')),
          TextField(
            controller: _title,
            decoration: InputDecoration(
                hintText: tr('যেমন: গণিত অধ্যায় ৩ পরীক্ষা',
                    'e.g. Math chapter 3 exam')),
          ),
          SectionTitle('Code'),
          Text(tr(
              'Code তুমি নিজে ঠিক করবে — ছাত্ররা এই code দিয়েই পরীক্ষা দেবে। ৪–২৪ অক্ষর, ইংরেজি অক্ষর/সংখ্যা/-/_।',
              'You set the code yourself — students enter it to take the exam. 4–24 characters, letters/digits/-/_ .')),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _code,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: tr('যেমন: math3-2026', 'e.g. math3-2026'),
                    errorText: _codeState == 'bad'
                        ? tr('Code ঠিক নয় (৪–২৪ অক্ষর, অক্ষর/সংখ্যা/-/_)',
                            'Invalid code (4–24 chars, letters/digits/-/_)')
                        : _codeState == 'taken'
                            ? tr('এই code আগেই ব্যবহৃত — অন্য code দাও',
                                'Code already taken — choose another')
                            : null,
                    helperText: _codeState == 'ok'
                        ? tr('✓ এই code খালি আছে', '✓ This code is free')
                        : null,
                  ),
                  onChanged: (_) => setState(() => _codeState = null),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _checkCode,
                child: Text(tr('খালি আছে?', 'Check')),
              ),
              IconButton(
                tooltip: tr('নিজে বানিয়ে দাও', 'Suggest a code'),
                icon: const Icon(Icons.casino_outlined),
                onPressed: () => setState(() {
                  _code.text = liveExamSuggestCode();
                  _codeState = null;
                }),
              ),
            ],
          ),
          SectionTitle(tr('সময় (মিনিট)', 'Time (minutes)')),
          Row(
            children: <Widget>[
              // +/- , সংখ্যায় tap করে টাইপ, চেপে ধরে রাখলে repeat।
              NumericStepper(
                value: _minutes,
                min: 1,
                max: 600,
                fontSize: 20,
                onChanged: (int v) => setState(() {
                  _minutes = v;
                  _minutesManual = true;
                }),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr(
                    'Default: প্রতি প্রশ্নে ১ মিনিট। শুরু হলে app বন্ধ থাকলেও সময় চলবে।',
                    'Default: 1 minute per question. Once started, time runs even if the app is closed.')),
              ),
            ],
          ),
          SectionTitle(tr('ভুল উত্তরে নেগেটিভ নম্বর', 'Negative marks')),
          Wrap(
            spacing: 8,
            children: <Widget>[
              for (final double v in <double>[0, 0.25])
                ChoiceChip(
                  label: Text(v == 0 ? tr('নেই', 'None') : tr('০.২৫', '0.25')),
                  selected: _negative == v,
                  onSelected: (_) => setState(() => _negative = v),
                ),
            ],
          ),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            onPressed: _busy ? null : _create,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check),
            label: Text(tr('পরীক্ষা তৈরি করো', 'Create exam')),
          ),
        ],
      ),
    );
  }
}

class LiveExamTakeScreen extends StatefulWidget {
  const LiveExamTakeScreen({super.key, this.code = ''});
  final String code;
  @override
  State<LiveExamTakeScreen> createState() => _LiveExamTakeScreenState();
}

class _LiveExamTakeScreenState extends State<LiveExamTakeScreen> {
  final TextEditingController _code = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _exam; // start RPC-র উত্তর

  @override
  void initState() {
    super.initState();
    _code.text = widget.code;
    if (widget.code.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _start());
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final String code = liveExamNormalizeCode(_code.text);
    if (!liveExamCodeValid(code)) {
      setState(() => _error = tr('Code ঠিকমতো লেখো (৪–২৪ অক্ষর)।',
          'Enter the code correctly (4–24 characters).'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final dynamic res = await _liveRpc('examelia_live_start',
          <String, dynamic>{'p_code': code, 'p_student_name': _liveMyName()});
      if (!mounted) return;
      final Map<String, dynamic> data = Map<String, dynamic>.from(res as Map);
      if (data['status'] == 'not_found') {
        setState(() {
          _busy = false;
          _error = tr(
              'এই code-এ কোনো পরীক্ষা পাওয়া যায়নি — code আবার দেখে লেখো।',
              'No exam found for this code — check the code and try again.');
        });
        return;
      }
      setState(() {
        _busy = false;
        _exam = data;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _liveErrorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? exam = _exam;
    if (exam != null && exam['status'] == 'running') {
      return LiveExamScreen(data: exam);
    }
    if (exam != null && exam['status'] == 'submitted') {
      return Scaffold(
        appBar: AppBar(
            title: const Text('Live Exam'),
            actions: <Widget>[fontSizeTopButton()]),
        body: LiveExamResultView(data: exam, canSelfMark: true),
      );
    }
    return Scaffold(
      appBar: AppBar(
          title: Text(tr('পরীক্ষা দাও', 'Take exam')),
          actions: <Widget>[fontSizeTopButton()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(tr(
              'শিক্ষকের দেওয়া code লেখো। শুরু চাপলেই সময় গোনা শুরু হবে — app বন্ধ করলেও সময় চলতেই থাকবে।',
              'Enter the code your teacher gave you. Time starts as soon as you begin and keeps running even if you close the app.')),
          const SizedBox(height: 14),
          TextField(
            controller: _code,
            autocorrect: false,
            textCapitalization: TextCapitalization.none,
            decoration: InputDecoration(
              labelText: 'Code',
              hintText: tr('যেমন: math3-2026', 'e.g. math3-2026'),
              errorText: _error,
            ),
            onSubmitted: (_) => _start(),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _busy ? null : _start,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.play_arrow),
            label: Text(tr('পরীক্ষা শুরু করো', 'Start exam')),
          ),
        ],
      ),
    );
  }
}

class LiveExamScreen extends StatefulWidget {
  const LiveExamScreen({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  State<LiveExamScreen> createState() => _LiveExamScreenState();
}

class _LiveExamScreenState extends State<LiveExamScreen>
    with WidgetsBindingObserver {
  late final String _code = widget.data['code'].toString();
  late final List<Map<String, dynamic>> _questions =
      ((widget.data['questions'] as List<dynamic>?) ?? <dynamic>[])
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> e) => Map<String, dynamic>.from(e))
          .toList();
  late final int _endAtMs =
      DateTime.parse(widget.data['end_at'].toString()).millisecondsSinceEpoch;
  final Map<int, int> _answers = <int, int>{}; // i -> option (lock)
  final Map<int, TextEditingController> _written =
      <int, TextEditingController>{};
  final Map<int, List<String>> _cqImages = <int, List<String>>{};
  final Map<String, Uint8List> _cqBytes = <String, Uint8List>{};
  final Set<int> _uploadingCq = <int>{};
  late final ValueNotifier<int> _secondsLeft =
      ValueNotifier<int>(_remainingSeconds());

  /// Floating counter (akter, ২০২৬-১২-২৬): কয়টার উত্তর
  /// হয়েছে / কয়টা বাকি — ওপরে সবসময় দেখা যাবে, প্রতি
  /// উত্তরে সঙ্গে সঙ্গে বদলাবে। শুধু এই pill-টাই rebuild
  /// হয়, পুরো প্রশ্ন তালিকা নয়।
  final ValueNotifier<int> _answeredCount = ValueNotifier<int>(0);

  int _countAnswered() {
    int n = 0;
    for (int idx = 0; idx < _questions.length; idx++) {
      final Map<String, dynamic> q = _questions[idx];
      final int i = (q['i'] as num?)?.toInt() ?? idx;
      final String type = (q['type'] ?? 'mcq').toString();
      if (type == 'mcq') {
        if (_answers.containsKey(i)) n++;
      } else if ((_cqImages[i] ?? const <String>[]).isNotEmpty ||
          (_written[i]?.text.trim().isNotEmpty ?? false)) {
        // লেখা উত্তর, CQ ছবি বা CQ note — যেকোনো একটা
        // থাকলেই ওই প্রশ্নের উত্তর হয়েছে ধরা হয়।
        n++;
      }
    }
    return n;
  }

  void _refreshAnsweredCount() {
    final int n = _countAnswered();
    if (_answeredCount.value != n) _answeredCount.value = n;
  }

  Timer? _timer;
  Timer? _persistTimer;
  bool _submitting = false;
  Map<String, dynamic>? _result;
  // উদ্দীপক group display (akter, ২০২৬-১২-২৫): header +
  // প্রশ্ন, আসল index (উত্তরের key) অপরিবর্তিত।
  late final List<(StimulusMcqGroup?, Map<String, dynamic>?, int, int)>
      _flatItems = _buildFlatItems();
  // Option/type একবারই: প্রতি card build-এ map/toList নয়।
  late final Map<int, List<String>> _optionsByI = <int, List<String>>{
    for (int idx = 0; idx < _questions.length; idx++)
      ((_questions[idx]['i'] as num?)?.toInt() ?? idx):
          ((_questions[idx]['options'] as List<dynamic>?) ?? <dynamic>[])
              .map((dynamic e) => e.toString())
              .toList(),
  };
  bool _dataPersisted = false;
  late final Map<int, String> _stemOverride = <int, String>{};

  List<(StimulusMcqGroup?, Map<String, dynamic>?, int, int)> _buildFlatItems() {
    final List<Question> asQuestions = <Question>[
      for (int idx = 0; idx < _questions.length; idx++)
        Question(
          id: '${_questions[idx]['i'] ?? idx}',
          classNo: 9,
          division: '',
          subject: '',
          chapter: '',
          source: 'board',
          type: (_questions[idx]['type'] ?? 'mcq').toString(),
          stem: (_questions[idx]['stem'] ?? '').toString(),
          options: const <String>[],
        ),
    ];
    final List<Object> items = groupStimulusItems(asQuestions);
    final Map<String, Map<String, dynamic>> byId =
        <String, Map<String, dynamic>>{
      for (int idx = 0; idx < _questions.length; idx++)
        '${_questions[idx]['i'] ?? idx}': _questions[idx],
    };
    final List<(StimulusMcqGroup?, Map<String, dynamic>?, int, int)> out =
        <(StimulusMcqGroup?, Map<String, dynamic>?, int, int)>[];
    int number = 1;
    for (final Object item in items) {
      if (item is StimulusMcqGroup) {
        out.add((item, null, number, -1));
        for (int k = 0; k < item.questions.length; k++) {
          final int qi = int.tryParse(item.questions[k].id) ?? -1;
          _stemOverride[qi] = item.questionTexts[k];
          out.add((null, byId[item.questions[k].id], number, qi));
          number++;
        }
      } else {
        final Question q = item as Question;
        final int qi = int.tryParse(q.id) ?? -1;
        out.add((null, byId[q.id], number, qi));
        number++;
      }
    }
    return out;
  }

  int _remainingSeconds() {
    final int ms = _endAtMs - DateTime.now().millisecondsSinceEpoch;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  TextEditingController _writtenFor(int i) =>
      _written.putIfAbsent(i, () => TextEditingController());

  // প্রশ্নের data একবারই encode — প্রতি tap-এ পুরো exam
  // আবার jsonEncode + prefs rewrite হলে scroll/tap আটকে
  // যেত (Self Test-এর একই hang, akter ২০২৬-১২-২৫)।
  late final String _dataJson = jsonEncode(widget.data);

  void _persistSession() {
    if (_result != null) return;
    // শুধু উত্তর save হয়; পুরো exam data আলাদা key-তে
    // একবারই — MCQ tap-এর পরের persist হালকা, lock-এর
    // পর আটকাবে না (akter, ২০২৬-১২-২৫)।
    final String payload = '{'
        '"code":${jsonEncode(_code)},'
        '"endAtMs":$_endAtMs,'
        '"answers":${jsonEncode(<String, int>{
          for (final MapEntry<int, int> e in _answers.entries)
            '${e.key}': e.value,
        })},'
        '"written":${jsonEncode(<String, String>{
          for (final MapEntry<int, TextEditingController> e in _written.entries)
            if (e.value.text.trim().isNotEmpty) '${e.key}': e.value.text,
        })},'
        '"cqImages":${jsonEncode(<String, List<String>>{
          for (final MapEntry<int, List<String>> e in _cqImages.entries)
            if (e.value.isNotEmpty) '${e.key}': e.value,
        })}'
        '}';
    unawaited(() async {
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        if (!_dataPersisted) {
          _dataPersisted = true;
          await prefs.setString(liveExamSessionDataKey, _dataJson);
        }
        await prefs.setString(liveExamSessionKey, payload);
      } catch (_) {}
    }());
  }

  void _persistSoon() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 700), _persistSession);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _persistTimer?.cancel();
      _persistSession();
    }
  }

  /// পরীক্ষা খোলার পর background-এ অল্প অল্প করে math
  /// parse cache — scroll-এ নতুন কার্ডে parse আটকাবে না।
  Future<void> _warmLiveMath() async {
    // শুধু প্রথম কয়েকটা প্রশ্ন, frame-এর ফাঁকে ফাঁকে: পুরো
    // exam warm করতে গিয়ে MCQ tap-এর সঙ্গে main thread
    // ভাগাভাগি হতো — lock-এর পর slow লাগত।
    final TextStyle stemStyle =
        TextStyle(fontSize: 16, height: 1.55, color: kInk);
    final TextStyle optionStyle =
        TextStyle(fontSize: 15.5, height: 1.45, color: kInk);
    final int limit = _questions.length < 12 ? _questions.length : 12;
    for (int idx = 0; idx < limit; idx++) {
      if (!mounted || _result != null) return;
      final Map<String, dynamic> q = _questions[idx];
      final int i = (q['i'] as num?)?.toInt() ?? idx;
      warmMathText(context, _stemOverride[i] ?? q['stem'].toString(),
          style: stemStyle);
      for (final String opt in _optionsByI[i] ?? const <String>[]) {
        warmMathText(context, opt, style: optionStyle);
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_warmLiveMath());
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted || _result != null) return;
      _secondsLeft.value = _remainingSeconds();
      if (_secondsLeft.value <= 0) _submit(auto: true);
    });
  }

  Future<void> _restore() async {
    final Map<String, dynamic>? session = await _loadLiveSession();
    if (session != null && session['code'].toString() == _code) {
      ((session['answers'] as Map<dynamic, dynamic>?) ?? <dynamic, dynamic>{})
          .forEach((dynamic k, dynamic v) {
        _answers[int.parse(k.toString())] = (v as num).toInt();
      });
      ((session['written'] as Map<dynamic, dynamic>?) ?? <dynamic, dynamic>{})
          .forEach((dynamic k, dynamic v) {
        _writtenFor(int.parse(k.toString())).text = v.toString();
      });
      ((session['cqImages'] as Map<dynamic, dynamic>?) ?? <dynamic, dynamic>{})
          .forEach((dynamic k, dynamic v) {
        if (v is List) {
          _cqImages[int.parse(k.toString())] =
              v.map((dynamic e) => e.toString()).toList();
        }
      });
      _refreshAnsweredCount();
      if (mounted) setState(() {});
    } else {
      _persistSession();
    }
    if (_remainingSeconds() <= 0 && mounted) {
      // সময় পেরিয়ে গেছে (app বন্ধ থাকা অবস্থায়) — auto-submit।
      _submit(auto: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_persistTimer?.isActive ?? false) {
      _persistTimer?.cancel();
      _persistSession();
    }
    _secondsLeft.dispose();
    _answeredCount.dispose();
    for (final TextEditingController c in _written.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCqImages(int i) async {
    if (!liveCqImageUploadEnabled) return;
    if (_uploadingCq.contains(i)) return;
    final String uid = AuthController.instance.user?.id ?? '';
    if (uid.isEmpty) return;
    try {
      final List<PlatformFile> picked =
          await FilePicker.pickFiles(type: FileType.image);
      if (picked.isEmpty) return;
      final List<String> current = _cqImages.putIfAbsent(i, () => <String>[]);
      setState(() => _uploadingCq.add(i));
      for (final PlatformFile file in picked) {
        if (current.length >= 6) break;
        final Uint8List bytes = await file.readAsBytes();
        if (bytes.isEmpty) continue;
        if (bytes.length > 6 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(tr('একটা ছবি ৬ MB-এর বেশি — ছোট ছবি দাও।',
                    'One image is over 6 MB — use a smaller image.'))));
          }
          continue;
        }
        String ext = file.name.contains('.')
            ? file.name.split('.').last.toLowerCase()
            : 'jpg';
        if (!<String>['jpg', 'jpeg', 'png', 'webp'].contains(ext)) ext = 'jpg';
        final String path =
            '$uid/$_code/$i/${DateTime.now().millisecondsSinceEpoch}_${current.length}.$ext';
        await Supabase.instance.client.storage
            .from(liveCqBucket)
            .uploadBinary(path, bytes,
                fileOptions: FileOptions(
                    contentType: ext == 'png'
                        ? 'image/png'
                        : ext == 'webp'
                            ? 'image/webp'
                            : 'image/jpeg',
                    upsert: false));
        current.add(path);
        _cqBytes[path] = bytes;
        _refreshAnsweredCount();
        _persistSession();
        if (mounted) setState(() {});
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'ছবি upload হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো। SQL চালানো না থাকলেও এমন হবে।',
                'Image upload failed — check internet and retry. This also happens if the SQL was not run.'))));
      }
    } finally {
      if (mounted) setState(() => _uploadingCq.remove(i));
    }
  }

  Future<void> _removeCqImage(int i, String path) async {
    _cqImages[i]?.remove(path);
    _cqBytes.remove(path);
    _refreshAnsweredCount();
    _persistSession();
    if (mounted) setState(() {});
    try {
      await Supabase.instance.client.storage
          .from(liveCqBucket)
          .remove(<String>[path]);
    } catch (_) {}
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || _result != null) return;
    setState(() => _submitting = true);
    try {
      final Map<String, dynamic> studentAnswers = <String, dynamic>{
        for (final MapEntry<int, int> e in _answers.entries)
          '${e.key}': e.value,
        for (final MapEntry<int, TextEditingController> e in _written.entries)
          if (e.value.text.trim().isNotEmpty) '${e.key}': e.value.text,
        if (_cqImages.values.any((List<String> v) => v.isNotEmpty))
          '__images': <String, List<String>>{
            for (final MapEntry<int, List<String>> e in _cqImages.entries)
              if (e.value.isNotEmpty) '${e.key}': e.value,
          },
      };
      final dynamic res =
          await _liveRpc('examelia_live_submit', <String, dynamic>{
        'p_code': _code,
        'p_student_answers': studentAnswers,
      });
      await _clearLiveSession();
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _submitting = false;
        _result = Map<String, dynamic>.from(res as Map);
      });
      if (auto) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('সময় শেষ — auto-submit হয়ে গেছে।',
                'Time over — auto-submitted.'))));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _persistSession();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr(
              'Submit হয়নি (ইন্টারনেট/server) — উত্তর save আছে, আবার Submit চাপো।',
              'Submit failed (internet/server) — answers are saved, tap Submit again.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? result = _result;
    if (result != null) {
      return Scaffold(
        appBar: AppBar(
            title: const Text('Live Exam'),
            actions: <Widget>[fontSizeTopButton()]),
        body: LiveExamResultView(data: result, canSelfMark: true),
      );
    }
    final String title = (widget.data['title'] ?? '').toString();
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(title.isEmpty ? 'Live Exam' : title),
          actions: <Widget>[
            fontSizeTopButton(),
            ValueListenableBuilder<int>(
              valueListenable: _secondsLeft,
              builder: (BuildContext context, int left, Widget? child) {
                final int m = left ~/ 60;
                final int sec = left % 60;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Text(
                      '${numStr(m)}:${sec.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: left <= 60 ? kBad : kPrimary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tr('Code: $_code · মোট ${numStr(_questions.length)}টি প্রশ্ন · MCQ একবার বাছলেই lock, বদলানো যাবে না।',
                      'Code: $_code · ${_questions.length} questions · MCQ locks once chosen.'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: kInk),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: <Widget>[
                  ListView.builder(
                    // ওপরে floating counter pill-এর জায়গা:
                    // প্রথম কার্ড pill-এর নিচে ঢাকা পড়বে না,
                    // scroll করলে pill ওপরেই ভেসে থাকবে।
                    padding: const EdgeInsets.fromLTRB(16, 54, 16, 16),
                    // কম cacheExtent: tap-এর সময় পর্দার বাইরের
                    // অনেক MathText card build-এর চাপ নয়।
                    cacheExtent: 600,
                    itemCount: _flatItems.length,
                    itemBuilder: (BuildContext context, int index) {
                      final (
                        StimulusMcqGroup? group,
                        Map<String, dynamic>? qOrNull,
                        int displayNumber,
                        int flatI
                      ) = _flatItems[index];
                      if (group != null) {
                        return stimulusHeaderCard(<int>[
                          for (int k = 0; k < group.questions.length; k++)
                            displayNumber + k,
                        ], group.stimulus);
                      }
                      final Map<String, dynamic> q = qOrNull!;
                      final int i = flatI >= 0
                          ? flatI
                          : (q['i'] as num?)?.toInt() ?? index;
                      final String type = (q['type'] ?? 'mcq').toString();
                      final List<String> options =
                          _optionsByI[i] ?? const <String>[];
                      return RepaintBoundary(
                        child: Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    CircleAvatar(
                                      radius: 14,
                                      backgroundColor:
                                          kPrimary.withValues(alpha: 0.12),
                                      child: Text(numStr(displayNumber),
                                          style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: kPrimary)),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(typeLabel(type),
                                        style: TextStyle(
                                            fontSize: 12, color: kMuted)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                MathText(
                                    _stemOverride[i] ?? q['stem'].toString(),
                                    style: TextStyle(
                                        fontSize: 16,
                                        height: 1.55,
                                        color: kInk)),
                                const SizedBox(height: 10),
                                if (type == 'mcq')
                                  StatefulBuilder(
                                    builder: (BuildContext context,
                                        StateSetter setLocal) {
                                      final int? chosen = _answers[i];
                                      return Column(
                                        children: <Widget>[
                                          for (int j = 0;
                                              j < options.length;
                                              j++)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 7),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                // Ripple-এর অপেক্ষা নয়:
                                                // tap-এর frame-এই lock
                                                // রঙ/border/তালা দেখাবে।
                                                splashColor: Colors.transparent,
                                                highlightColor:
                                                    Colors.transparent,
                                                onTap: chosen != null
                                                    ? null
                                                    : () {
                                                        _answers[i] = j;
                                                        setLocal(() {});
                                                        _persistSoon();
                                                        _refreshAnsweredCount();
                                                      },
                                                child: Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 12,
                                                      vertical: 10),
                                                  decoration: BoxDecoration(
                                                    color: chosen == j
                                                        ? kSoft
                                                        : kSurface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                    border: Border.all(
                                                      color: chosen == j
                                                          ? kPrimary
                                                          : kBorder,
                                                      width:
                                                          chosen == j ? 1.6 : 1,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    children: <Widget>[
                                                      optionCircleLetter(
                                                          optionLettersForSubject(
                                                              '${q['subject'] ?? widget.data['subject'] ?? ''}',
                                                              sampleText:
                                                                  '${q['stem'] ?? ''} ${options.join(' ')}')[j],
                                                          filled: chosen == j),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: MathText(
                                                            options[j],
                                                            style: TextStyle(
                                                                fontSize: 15.5,
                                                                height: 1.45,
                                                                color: kInk)),
                                                      ),
                                                      if (chosen == j)
                                                        Icon(Icons.lock,
                                                            size: 15,
                                                            color: kMuted),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  )
                                else if (type == 'cq')
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                          liveCqImageUploadEnabled
                                              ? tr(
                                                  'খাতায় লিখে প্রতিটা পৃষ্ঠার ছবি upload করো (সর্বোচ্চ ৬টা)। শিক্ষক ছবি দেখে নম্বর দেবেন।',
                                                  'Write in your notebook and upload a photo of each page (max 6). Your teacher will mark from the photos.')
                                              : tr(
                                                  'খাতায় উত্তর লেখো। ছবি পাঠানো এখন বন্ধ আছে — শিক্ষক যেভাবে বলেছেন সেভাবে খাতা দেখাও, আর চাইলে নিচে ছোট note লেখো।',
                                                  'Write the answer in your notebook. Photo sending is off for now — show your notebook as your teacher instructed, and add a short note below if you like.'),
                                          style: TextStyle(
                                              color: kMuted, height: 1.45)),
                                      const SizedBox(height: 10),
                                      if ((_cqImages[i] ?? const <String>[])
                                          .isNotEmpty)
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: <Widget>[
                                            for (final String path
                                                in _cqImages[i]!)
                                              Stack(children: <Widget>[
                                                liveCqThumb(path,
                                                    bytes: _cqBytes[path]),
                                                Positioned(
                                                  right: 0,
                                                  top: 0,
                                                  child: InkWell(
                                                    onTap: () =>
                                                        _removeCqImage(i, path),
                                                    child: Container(
                                                      decoration:
                                                          const BoxDecoration(
                                                              color: Colors
                                                                  .black54,
                                                              shape: BoxShape
                                                                  .circle),
                                                      padding:
                                                          const EdgeInsets.all(
                                                              3),
                                                      child: const Icon(
                                                          Icons.close,
                                                          size: 15,
                                                          color: Colors.white),
                                                    ),
                                                  ),
                                                ),
                                              ]),
                                          ],
                                        ),
                                      if (liveCqImageUploadEnabled) ...<Widget>[
                                        const SizedBox(height: 10),
                                        OutlinedButton.icon(
                                          onPressed: _uploadingCq.contains(i)
                                              ? null
                                              : () => _pickCqImages(i),
                                          icon: _uploadingCq.contains(i)
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2))
                                              : const Icon(Icons
                                                  .add_photo_alternate_outlined),
                                          label: Text(tr('খাতার ছবি upload করো',
                                              'Upload notebook photo')),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _writtenFor(i),
                                        minLines: 1,
                                        maxLines: 3,
                                        decoration: InputDecoration(
                                          hintText: tr(
                                              'চাইলে ছোট note লেখো (optional)…',
                                              'Optional short note…'),
                                          border: const OutlineInputBorder(),
                                        ),
                                        onChanged: (_) {
                                          _refreshAnsweredCount();
                                          _persistSoon();
                                        },
                                      ),
                                    ],
                                  )
                                else
                                  TextField(
                                    controller: _writtenFor(i),
                                    minLines: 3,
                                    maxLines: 8,
                                    decoration: InputDecoration(
                                      hintText: tr('তোমার উত্তর এখানে লেখো…',
                                          'Write your answer here…'),
                                      border: const OutlineInputBorder(),
                                    ),
                                    onChanged: (_) {
                                      _refreshAnsweredCount();
                                      _persistSoon();
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  // Floating counter: উত্তর দিয়েছ কয়টা, বাকি
                  // কয়টা — scroll যেখানেই হোক ওপরে দেখা
                  // যাবে, প্রতি উত্তরে সঙ্গে সঙ্গে বদলায়।
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: ValueListenableBuilder<int>(
                        valueListenable: _answeredCount,
                        builder:
                            (BuildContext context, int answered, Widget? _) {
                          final int left = _questions.length - answered;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: kSurface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: kPrimary, width: 1.2),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              tr('উত্তর দিয়েছ ${numStr(answered)}টি · বাকি ${numStr(left)}টি',
                                  'Answered ${numStr(answered)} · ${numStr(left)} left'),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: kPrimary,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _submitting ? null : () => _submit(),
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                    label: Text(tr('Submit করো', 'Submit')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Submit-এর পরের ফল: নম্বর + প্রতি প্রশ্নে নিজের উত্তর ও সঠিক
/// উত্তর। লেখা উত্তরে ছাত্র নিজে ঠিক/ভুল mark দিতে পারে
/// (canSelfMark) — শিক্ষকের view-তে শুধু দেখা যায়।
class LiveExamResultView extends StatefulWidget {
  const LiveExamResultView({
    super.key,
    required this.data,
    this.canSelfMark = false,
    this.canTeacherMark = false,
  });
  final Map<String, dynamic> data;
  final bool canSelfMark;
  final bool canTeacherMark;
  @override
  State<LiveExamResultView> createState() => _LiveExamResultViewState();
}

class _LiveExamResultViewState extends State<LiveExamResultView> {
  late double _score = (widget.data['score'] as num?)?.toDouble() ?? 0;
  late final int _total = (widget.data['total'] as num?)?.toInt() ?? 0;
  late final Map<String, dynamic> _selfMarks = Map<String, dynamic>.from(
      (widget.data['self_marks'] as Map<dynamic, dynamic>?) ??
          <dynamic, dynamic>{});
  bool _marking = false;
  late final Map<String, dynamic> _teacherMarks = Map<String, dynamic>.from(
      (widget.data['teacher_marks'] as Map<dynamic, dynamic>?) ??
          <dynamic, dynamic>{});
  final Map<int, TextEditingController> _markInputs =
      <int, TextEditingController>{};

  Future<void> _teacherMark(int i, String type) async {
    final double? value = double.tryParse(_markInputs[i]?.text.trim() ?? '');
    final double maxMark = type == 'cq' ? 10 : 1;
    if (value == null || value < 0 || value > maxMark) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('নম্বর ০–${liveScoreStr(maxMark)}-এর মধ্যে দাও।',
              'Enter a mark between 0 and $maxMark.'))));
      return;
    }
    setState(() {
      _teacherMarks['$i'] = value;
      _marking = true;
    });
    try {
      final dynamic res =
          await _liveRpc('examelia_live_teacher_mark', <String, dynamic>{
        'p_code': widget.data['code'].toString(),
        'p_student_id': widget.data['student_id'].toString(),
        'p_teacher_marks': _teacherMarks,
      });
      if (!mounted) return;
      final Map<String, dynamic> data = Map<String, dynamic>.from(res as Map);
      setState(() {
        _score = (data['score'] as num?)?.toDouble() ?? _score;
        _marking = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('নম্বর সেভ হয়েছে ✓', 'Mark saved ✓'))));
    } catch (e) {
      if (mounted) {
        setState(() => _marking = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_liveErrorText(e))));
      }
    }
  }

  Future<void> _selfMark(int i, bool right) async {
    if (_marking) return;
    setState(() {
      _selfMarks['$i'] = right;
      _marking = true;
    });
    try {
      final dynamic res =
          await _liveRpc('examelia_live_self_mark', <String, dynamic>{
        'p_code': widget.data['code'].toString(),
        'p_self_marks': _selfMarks,
      });
      if (!mounted) return;
      final Map<String, dynamic> data = Map<String, dynamic>.from(res as Map);
      setState(() {
        _score = (data['score'] as num?)?.toDouble() ?? _score;
        _marking = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _marking = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_liveErrorText(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> questions =
        ((widget.data['questions'] as List<dynamic>?) ?? <dynamic>[])
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> e) => Map<String, dynamic>.from(e))
            .toList();
    final Map<int, Map<String, dynamic>> correct = <int, Map<String, dynamic>>{
      for (final dynamic raw
          in (widget.data['correct'] as List<dynamic>?) ?? <dynamic>[])
        if (raw is Map)
          (raw['i'] as num).toInt(): Map<String, dynamic>.from(raw),
    };
    final Map<String, dynamic> studentAnswers = Map<String, dynamic>.from(
        (widget.data['student_answers'] as Map<dynamic, dynamic>?) ??
            <dynamic, dynamic>{});
    final String title = (widget.data['title'] ?? '').toString();
    // Lazy: সব প্রশ্নের MathText card একসঙ্গে নয়।
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: questions.length + 1,
      itemBuilder: (BuildContext context, int rawIndex) {
        if (rawIndex > 0) {
          final int index = rawIndex - 1;
          return _resultQuestionCard(questions, correct, studentAnswers, index);
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            color: kSoft,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: <Widget>[
                  if (title.isNotEmpty)
                    Text(title,
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: kInk)),
                  const SizedBox(height: 6),
                  Text(
                    tr('নম্বর: ${liveScoreStr(_score)} / ${numStr(_total)}',
                        'Score: $_score / $_total'),
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: kPrimary),
                  ),
                  Text('Code: ${widget.data['code']}',
                      style: TextStyle(color: kMuted)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _resultQuestionCard(
      List<Map<String, dynamic>> questions,
      Map<int, Map<String, dynamic>> correct,
      Map<String, dynamic> studentAnswers,
      int index) {
    return Builder(builder: (BuildContext context) {
      final Map<String, dynamic> q = questions[index];
      final int i = (q['i'] as num?)?.toInt() ?? index;
      final String type = (q['type'] ?? 'mcq').toString();
      final List<String> options =
          ((q['options'] as List<dynamic>?) ?? <dynamic>[])
              .map((dynamic e) => e.toString())
              .toList();
      final dynamic given = studentAnswers['$i'];
      final int correctIndex =
          (correct[i]?['correct_index'] as num?)?.toInt() ?? -1;
      final String correctAnswer = (correct[i]?['answer'] ?? '').toString();
      final bool? selfMark =
          _selfMarks['$i'] is bool ? _selfMarks['$i'] as bool : null;
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('${numStr(index + 1)}. ${typeLabel(type)}',
                  style:
                      TextStyle(fontWeight: FontWeight.w800, color: kPrimary)),
              const SizedBox(height: 6),
              MathText(q['stem'].toString(),
                  style: TextStyle(fontSize: 16, height: 1.55, color: kInk)),
              const SizedBox(height: 10),
              if (type == 'mcq') ...<Widget>[
                for (int j = 0; j < options.length; j++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: <Widget>[
                        optionCircleLetter(
                            optionLettersForSubject(
                                '${q['subject'] ?? widget.data['subject'] ?? ''}',
                                sampleText:
                                    '${q['stem'] ?? ''} ${options.join(' ')}')[j],
                            filled: given is num && given.toInt() == j),
                        const SizedBox(width: 10),
                        Expanded(
                          child: MathText(options[j],
                              style: TextStyle(
                                  fontSize: 15.5, height: 1.45, color: kInk)),
                        ),
                        if (j == correctIndex)
                          Icon(Icons.check_circle, size: 18, color: kGood),
                        if (given is num &&
                            given.toInt() == j &&
                            j != correctIndex)
                          Icon(Icons.cancel, size: 18, color: kBad),
                      ],
                    ),
                  ),
                if (given == null)
                  Text(tr('উত্তর দাওনি', 'Not answered'),
                      style: TextStyle(color: kMuted)),
              ] else ...<Widget>[
                Text(tr('তোমার উত্তর:', 'Your answer:'),
                    style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
                const SizedBox(height: 4),
                if (given == null || given.toString().trim().isEmpty)
                  Text(tr('উত্তর লেখোনি', 'No answer written'),
                      style: TextStyle(color: kMuted))
                else
                  MathText(given.toString(),
                      answerSteps: true,
                      style:
                          TextStyle(fontSize: 15.5, height: 1.6, color: kInk)),
                if ((liveCqImagesOf(studentAnswers)[i] ?? const <String>[])
                    .isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(tr('খাতার ছবি:', 'Notebook photos:'),
                      style:
                          TextStyle(fontWeight: FontWeight.w700, color: kInk)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final String path
                          in liveCqImagesOf(studentAnswers)[i]!)
                        liveCqThumb(path, size: 130),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Text(tr('সঠিক উত্তর:', 'Correct answer:'),
                    style:
                        TextStyle(fontWeight: FontWeight.w700, color: kGood)),
                const SizedBox(height: 4),
                if (correctAnswer.trim().isEmpty)
                  Text(tr('সঠিক উত্তর এখনো যোগ করা হয়নি।',
                      'Correct answer not added yet.'))
                else
                  MathText(correctAnswer,
                      answerSteps: true,
                      style:
                          TextStyle(fontSize: 15.5, height: 1.6, color: kInk)),
                const SizedBox(height: 10),
                if (widget.canSelfMark && type != 'cq')
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      ChoiceChip(
                        label: Text(tr('✓ ঠিক', '✓ Right')),
                        selected: selfMark == true,
                        onSelected: (_) => _selfMark(i, true),
                      ),
                      ChoiceChip(
                        label: Text(tr('✗ ভুল', '✗ Wrong')),
                        selected: selfMark == false,
                        onSelected: (_) => _selfMark(i, false),
                      ),
                    ],
                  )
                else if (selfMark != null && type != 'cq')
                  Text(
                      selfMark
                          ? tr('ছাত্র নিজে ঠিক mark দিয়েছে',
                              'Student marked it right')
                          : tr('ছাত্র নিজে ভুল mark দিয়েছে',
                              'Student marked it wrong'),
                      style: TextStyle(color: kMuted)),
                if (_teacherMarks['$i'] is num)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        tr('শিক্ষকের নম্বর: ${liveScoreStr((_teacherMarks['$i'] as num).toDouble())} / ${liveScoreStr(type == 'cq' ? 10 : 1)}',
                            'Teacher mark: ${_teacherMarks['$i']} / ${type == 'cq' ? 10 : 1}'),
                        style: TextStyle(
                            fontWeight: FontWeight.w900, color: kPrimary)),
                  )
                else if (type == 'cq' && widget.canSelfMark)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        tr('শিক্ষক ছবি দেখে নম্বর দিলে এখানে দেখাবে।',
                            'Your teacher mark will appear here.'),
                        style: TextStyle(color: kMuted)),
                  ),
                if (widget.canTeacherMark)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: <Widget>[
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _markInputs.putIfAbsent(
                              i,
                              () => TextEditingController(
                                  text: _teacherMarks['$i']?.toString() ?? '')),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: tr(
                                'নম্বর / ${liveScoreStr(type == 'cq' ? 10 : 1)}',
                                'Mark / ${type == 'cq' ? 10 : 1}'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed:
                            _marking ? null : () => _teacherMark(i, type),
                        child: Text(tr('নম্বর দাও', 'Save mark')),
                      ),
                    ]),
                  ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class LiveExamResultsScreen extends StatefulWidget {
  const LiveExamResultsScreen({super.key, required this.code});
  final String code;
  @override
  State<LiveExamResultsScreen> createState() => _LiveExamResultsScreenState();
}

class _LiveExamResultsScreenState extends State<LiveExamResultsScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final dynamic res = await _liveRpcPatient(
          'examelia_live_results', <String, dynamic>{'p_code': widget.code});
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(res as Map);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = _liveErrorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic>? data = _data;
    return Scaffold(
      appBar: AppBar(
          title: Text(tr('ফলাফল · ${widget.code}', 'Results · ${widget.code}')),
          actions: <Widget>[fontSizeTopButton()]),
      body: _loading && data == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 10),
                  Text(tr('ফলাফল আসছে…', 'Loading results…'),
                      style: TextStyle(color: kMuted)),
                ],
              ),
            )
          : _error != null && data == null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(_error!),
                          TextButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh),
                            label: Text(tr('আবার চেষ্টা করো', 'Retry')),
                          ),
                        ],
                      )))
              : data == null
                  ? const Center(child: CircularProgressIndicator())
                  : Builder(builder: (BuildContext context) {
                      final List<dynamic> results =
                          (data['results'] as List<dynamic>?) ?? <dynamic>[];
                      final Widget codeCard = Card(
                        child: ListTile(
                          leading: Icon(Icons.key, color: kPrimary),
                          title: Text(
                              tr('পরীক্ষার code: ${widget.code}',
                                  'Exam code: ${widget.code}'),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, color: kInk)),
                          subtitle: Text(tr(
                              'এই code ছাত্রদের দাও, তারা এটা দিয়েই পরীক্ষা দেবে।',
                              'Give this code to students to take the exam.')),
                          trailing: liveCodeCopyButton(context, widget.code),
                        ),
                      );
                      if (results.isEmpty) {
                        return ListView(
                          padding: const EdgeInsets.all(16),
                          children: <Widget>[
                            codeCard,
                            const SizedBox(height: 16),
                            Center(
                                child: Text(tr('এখনো কেউ জমা দেয়নি।',
                                    'Nobody has submitted yet.'))),
                          ],
                        );
                      }
                      final List<dynamic> rows =
                          results.where((dynamic e) => e is Map).toList();
                      // Lazy: ছাত্র অনেক হলেও সব card একসঙ্গে নয়।
                      return ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: rows.length + 1,
                        itemBuilder: (BuildContext context, int rawI) {
                          if (rawI == 0) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                codeCard,
                                const SizedBox(height: 10),
                                Text(
                                    tr('${numStr(results.length)}জন জমা দিয়েছে',
                                        '${results.length} submitted'),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: kInk)),
                                const SizedBox(height: 10),
                              ],
                            );
                          }
                          final dynamic raw = rows[rawI - 1];
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    kPrimary.withValues(alpha: 0.12),
                                child: Icon(Icons.person, color: kPrimary),
                              ),
                              title: Text(
                                  (raw['student_name'] ?? '').toString().isEmpty
                                      ? tr('ছাত্র', 'Student')
                                      : raw['student_name'].toString(),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: kInk)),
                              subtitle: Text(tr(
                                  'নম্বর ${liveScoreStr((raw['score'] as num?)?.toDouble() ?? 0)}/${numStr((raw['total'] as num?)?.toInt() ?? 0)}',
                                  'Score ${raw['score']}/${raw['total']}')),
                              trailing:
                                  Icon(Icons.chevron_right, color: kMuted),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(
                                        title: Text((raw['student_name'] ?? '')
                                            .toString()),
                                        actions: <Widget>[fontSizeTopButton()]),
                                    body: LiveExamResultView(
                                      data: <String, dynamic>{
                                        'code': widget.code,
                                        'title': data['title'],
                                        'score': raw['score'],
                                        'total': raw['total'],
                                        'questions': data['questions'],
                                        'correct': data['correct'],
                                        'student_answers':
                                            raw['student_answers'],
                                        'self_marks': raw['self_marks'],
                                        'teacher_marks': raw['teacher_marks'],
                                        'student_id': raw['student_id'],
                                      },
                                      canTeacherMark: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    }),
    );
  }
}

// ---- Web নতুন version Update বাটন (service worker) ----
class _WebUpdateButton extends StatefulWidget {
  const _WebUpdateButton();
  @override
  State<_WebUpdateButton> createState() => _WebUpdateButtonState();
}

class _WebUpdateButtonState extends State<_WebUpdateButton> {
  bool _show = false;
  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    watchWebUpdate(const int.fromEnvironment('EXAMELIA_BUILD'), () {
      if (mounted) setState(() => _show = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: kGood,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => forceWebUpdate(),
        icon: const Icon(Icons.system_update_alt, size: 16),
        label: Text(tr('আপডেট', 'Update'),
            style: TextStyle(color: kOnPrimary, fontWeight: FontWeight.w900)),
      ),
    );
  }
}

/// ── SSC English 1st Paper: marks distribution অনুযায়ী সাজানো ──
/// Latest (SSC 2027, NCTB 2025 notice): Part A Reading 70 +
/// Part B Writing 30 = 100। Q1 MCQ 7 (Seen), Q2 Answering 10
/// (Seen), Q3 Gap filling 5 (Seen-2), Q4 Information transfer 5
/// (Unseen), Q5 Summary 10 (Unseen), Q6 Matching 5, Q7
/// Re-arranging 8, Q8 Poems 10, Q9 Stories 10, Q10 Completing
/// story 15, Q11 Dialogue 15।
const List<(String, String, String, int)> sscEnglishFirstSections =
    <(String, String, String, int)>[
  ('Q1', 'Seen Passage · MCQ', 'Part A · Reading', 7),
  ('Q2', 'Seen Passage · Answering Questions', 'Part A · Reading', 10),
  ('Q3', 'Seen Passage · Gap Filling (without clues)', 'Part A · Reading', 5),
  ('Q4', 'Unseen Passage · Information Transfer', 'Part A · Reading', 5),
  ('Q5', 'Unseen Passage · Writing Summary', 'Part A · Reading', 10),
  ('Q6', 'Matching (Columns A, B, C)', 'Part A · Reading', 5),
  ('Q7', 'Re-arranging Sentences', 'Part A · Reading', 8),
  ('Q8', 'Answering Questions from Poems', 'Part A · Reading', 10),
  ('Q9', 'Answering Questions from Stories', 'Part A · Reading', 10),
  ('Q10', 'Completing Story', 'Part B · Writing', 15),
  ('Q11', 'Writing Dialogue', 'Part B · Writing', 15),
];

String _passageCacheKey(int classNo, String subject) =>
    'passage_pack_${normalizeClassNo(classNo)}_$subject';

List<Map<dynamic, dynamic>> _parsePassages(String json) {
  try {
    final dynamic decoded = jsonDecode(json);
    final dynamic raw =
        decoded is Map ? (decoded['passages'] ?? decoded['packs']) : decoded;
    if (raw is List) {
      final List<Map<dynamic, dynamic>> out = <Map<dynamic, dynamic>>[];
      for (final dynamic e in raw) {
        if (e is Map && e['passages'] is List) {
          for (final dynamic p in e['passages'] as List<dynamic>) {
            if (p is Map) out.add(p);
          }
        } else if (e is Map) {
          out.add(e);
        }
      }
      return dedupePassageEntries(out);
    }
  } catch (_) {}
  return const <Map<dynamic, dynamic>>[];
}

/// একই lesson-এর একই passage board/college variant হিসেবে
/// বারবার এলে (HSC Lesson 4 ×8, build 173) এক entry-তে
/// merge: প্রশ্ন সব থাকে, row একটা। Core text = শেষের
/// source লাইন বাদে normalized passage।
List<Map<dynamic, dynamic>> dedupePassageEntries(
    List<Map<dynamic, dynamic>> entries) {
  String coreOf(Map<dynamic, dynamic> p) {
    String text = _pStr(p, <String>['passage', 'text', 'content'])
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // শেষে [Board 2024] / — College জাতীয় source লাইন বাদ।
    text = text.replaceAll(
        RegExp(
            r'[\[(—-][^\])]{0,80}(board|college|school|test)[^\])]{0,40}[\])]?$'),
        '');
    return text.trim();
  }

  final Map<String, Map<dynamic, dynamic>> byKey =
      <String, Map<dynamic, dynamic>>{};
  final List<Map<dynamic, dynamic>> out = <Map<dynamic, dynamic>>[];
  for (final Map<dynamic, dynamic> p in entries) {
    final String core = coreOf(p);
    if (core.length < 80) {
      out.add(p);
      continue;
    }
    final String key = '${_pStr(p, <String>['kind'])}|${_pStr(p, <String>[
          'lesson',
          'title'
        ])}|$core';
    final Map<dynamic, dynamic>? kept = byKey[key];
    if (kept == null) {
      final Map<dynamic, dynamic> copy = Map<dynamic, dynamic>.of(p);
      byKey[key] = copy;
      out.add(copy);
      continue;
    }
    final List<dynamic> keptQs = kept['questions'] is List
        ? kept['questions'] as List<dynamic>
        : <dynamic>[];
    final Set<String> seen = keptQs
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> q) =>
            '${_pStr(q, <String>['section', 'questionNo'])}|${_pStr(q, <String>[
                  'stem',
                  'question'
                ]).trim().toLowerCase()}')
        .toSet();
    final dynamic incoming = p['questions'];
    if (incoming is List) {
      for (final dynamic q in incoming) {
        if (q is Map &&
            seen.add('${_pStr(q, <String>[
                  'section',
                  'questionNo'
                ])}|${_pStr(q, <String>[
                  'stem',
                  'question'
                ]).trim().toLowerCase()}')) {
          keptQs.add(q);
        }
      }
    }
    kept['questions'] = keptQs;
    if (_pStr(kept, <String>['meaning', 'banglaMeaning']).isEmpty &&
        _pStr(p, <String>['meaning', 'banglaMeaning']).isNotEmpty) {
      kept['meaning'] = p['meaning'] ?? p['banglaMeaning'];
    }
  }
  return out;
}

/// বড় passage pack (SSC ~2MB) UI thread-এ parse নয় —
/// compute isolate-এ শুধু count যাচাই (akter slowness audit)।
int passageCountInJson(String json) =>
    _parsePassages(json).where(_hasPassageText).length;

/// Isolate-এ একবারই parse: আগে count যাচাইয়ে ৩ বার +
/// screen-এ UI thread-এ আবার পুরো pack parse হতো।
List<Map<dynamic, dynamic>> parsePassagesJson(String json) =>
    _parsePassages(json).where(_hasPassageText).toList();

final Map<int, List<Map<dynamic, dynamic>>> _passageCache =
    <int, List<Map<dynamic, dynamic>>>{};

List<Map<dynamic, dynamic>> _passagesCached(String json) {
  final int key = Object.hash(json.length, json.hashCode);
  final List<Map<dynamic, dynamic>>? hit = _passageCache[key];
  if (hit != null) return hit;
  final List<Map<dynamic, dynamic>> out =
      _parsePassages(json).where(_hasPassageText).toList();
  if (_passageCache.length > 4) _passageCache.clear();
  _passageCache[key] = out;
  return out;
}

String _pStr(Map<dynamic, dynamic> m, List<String> keys) {
  for (final String k in keys) {
    final String v = (m[k] ?? '').toString().trim();
    if (v.isNotEmpty) return v;
  }
  return '';
}

/// Passage-এর chapter: explicit chapter/unit; "Unit 3: Lesson 1"
/// আকারে থাকলে কোলনের আগের অংশ chapter, পরের অংশ lesson।
String _passageChapter(Map<dynamic, dynamic> p) {
  final String unit = _pStr(p, <String>['unit']);
  if (unit.isNotEmpty) return unit;
  final String chapter = _pStr(p, <String>['chapter']);
  if (chapter.contains(':')) return chapter.split(':').first.trim();
  final RegExpMatch? m =
      RegExp(r'^(.*?)\s+(Lesson\s+\S+.*)$', caseSensitive: false)
          .firstMatch(chapter);
  if (m != null) return m.group(1)!.trim();
  return chapter;
}

String _passageLesson(Map<dynamic, dynamic> p) {
  final String lesson = _pStr(p, <String>['lesson']);
  if (lesson.isNotEmpty) return lesson;
  final String chapter = _pStr(p, <String>['chapter']);
  if (chapter.contains(':')) {
    return chapter.split(':').skip(1).join(':').trim();
  }
  final RegExpMatch? m =
      RegExp(r'^(.*?)\s+(Lesson\s+\S+.*)$', caseSensitive: false)
          .firstMatch(chapter);
  if (m != null) return m.group(2)!.trim();
  final String title = _pStr(p, <String>['title', 'name']);
  return title.isNotEmpty ? title : chapter;
}

bool _hasPassageText(Map<dynamic, dynamic> p) =>
    _pStr(p, <String>['passage', 'text', 'content']).isNotEmpty;

/// Board/school label: SSC/HSC-তে কোন board-এ বা কোন
/// school/college-এর test-এ এসেছিল (passage বা প্রশ্নে থাকলে)।
List<String> _passageSourceLabels(Map<dynamic, dynamic> m) {
  final String board = _pStr(m, <String>['board']);
  if (board.isEmpty) return const <String>[];
  final String year = _pStr(m, <String>['year']);
  // সব জায়গায় একই রূপ: short board + year (DB 2024)।
  final String name = boardTitle(board);
  return <String>[year.isEmpty ? name : '$name $year'];
}

List<String> _allPassageLabels(Map<dynamic, dynamic> p) {
  final List<String> out = _passageSourceLabels(p);
  final dynamic qs = p['questions'];
  if (qs is List) {
    for (final dynamic q in qs) {
      if (q is Map) {
        for (final String l in _passageSourceLabels(q)) {
          if (!out.contains(l)) out.add(l);
        }
      }
    }
  }
  return out;
}

/// Passage-এর ভেতরে শুধু sample/marks pattern-এর item,
/// pattern order-এ (akter, build 171: Unseen-এর ভেতরে
/// Summary-র নিচে gap filling আর অসংলগ্ন প্রশ্ন ঢুকে
/// ছিল)। SSC Seen Q1–Q3, Unseen Q4–Q5; HSC Seen
/// Q1+Q2+Q3; Class 6–8 Seen Q1–Q4, Unseen Q5–Q7।
/// বাইরের section-এর প্রশ্ন এই screen-এ দেখাবে না —
/// data মুছে না, নিজের Q-section/পরিচালনায় থাকে।
@visibleForTesting
List<String> passagePatternSlots(int classNo, bool unseen,
    {bool poem = false}) {
  final int c = normalizeClassNo(classNo);
  if (poem) {
    // Poem pack (kind=poem): Class 6-8 Q10, SSC Q8,
    // HSC Q11 Theme — নইলে poem প্রশ্ন filter-এ লুকাত।
    if (c >= 6 && c <= 8) return const <String>['Q10 · Poems'];
    if (c == 9) return const <String>['Q8 · Poems'];
    if (c == 11) return const <String>['Q11 · Theme of Poem'];
    return const <String>[];
  }
  if (c == 9) {
    return unseen
        ? const <String>[
            'Q3 · Gap Filling',
            'Q4 · Information Transfer',
            'Q5 · Summary',
          ]
        : const <String>[
            'Q1 · MCQ',
            'Q2 · Answering Questions',
            'Q3 · Gap Filling',
          ];
  }
  if (c == 11) {
    return const <String>[
      'Q1 · MCQ',
      'Q1 · Answering Questions',
      'Q2 · Flow Chart',
      'Q3 · Summary',
    ];
  }
  if (c >= 6 && c <= 8) {
    return unseen
        ? const <String>[
            'Q5 · Information Transfer',
            'Q6 · True/False',
            'Q7 · Summary',
          ]
        : const <String>[
            'Q1 · MCQ',
            'Q2 · Answering Questions',
            'Q3 · Gap Filling',
            'Q4 · Vocabulary',
          ];
  }
  return const <String>[];
}

/// প্রশ্নটা কোন pattern slot-এ যাবে; pattern-এর বাইরে
/// হলে null (passage screen-এ দেখাবে না)।
@visibleForTesting
String? passageQuestionSlot(int classNo, bool unseen, Map<dynamic, dynamic> q,
    {bool poem = false}) {
  final int c = normalizeClassNo(classNo);
  final List<String> slots = passagePatternSlots(c, unseen, poem: poem);
  if (slots.isEmpty) return _passageQuestionGroup(q);
  // 'Q.3' / 'Q 3' / 'q3' একই section (আগে Q.3 মিলত না
  // বলে Q3 Gap প্রশ্ন Practice/Make থেকে লুকিয়ে যেত)।
  final String section = _pStr(q, <String>['section', 'questionNo'])
      .toUpperCase()
      .replaceAll(RegExp(r'[\s.]'), '');
  final String type = _pStr(q, <String>['type']).toLowerCase();
  final String stem = _pStr(q, <String>['stem', 'question']).toLowerCase();
  if (poem) {
    // Poem lesson-এর প্রশ্ন Seen pack-এ Q1/Q2 label-এও আসতে
    // পারে (kind='seen' poem) — সেগুলো Q8 Poems slot-এই
    // যাবে, filter-এ লুকাবে না। অন্য pattern section
    // (Q3 gap, Q6 matching, Q9 story…) poem-এ ঢুকবে না।
    final String own = slots.first.split(' ·').first; // Q8/Q10/Q11
    if (section.isEmpty ||
        section == own ||
        section == 'Q1' ||
        section == 'Q2' ||
        section == 'Q1A' ||
        section == 'Q1B' ||
        section == 'Q8' ||
        section == 'Q10' ||
        section == 'Q11') {
      return slots.first;
    }
    return null;
  }
  if (section == 'Q9' && normalizeClassNo(classNo) == 9) {
    return 'Q9 · Stories';
  }
  String? bySection(String sec) {
    for (final String slot in slots) {
      if (slot.startsWith('$sec ·')) return slot;
    }
    return null;
  }

  String? gapSlot() {
    for (final String slot in slots) {
      if (slot.contains('Gap Filling')) return slot;
    }
    return null;
  }

  // Gap item চেনা: section/chapter/type-এ gap/fill নাম,
  // বা stem-এর স্পষ্ট fill-in নির্দেশ। Section-এ Q-নম্বর
  // না থাকলেও (যেমন 'Gap Filling') Q3 লুকাবে না।
  bool gapLike() {
    final String hay = '${section.toLowerCase()} ${_pStr(q, <String>[
          'chapter'
        ]).toLowerCase()} $type';
    if (hay.contains('gap') ||
        hay.contains('fillintheblank') ||
        hay.contains('fillinthegap')) {
      return true;
    }
    final String head = stem.length > 220 ? stem.substring(0, 220) : stem;
    return head.contains('fill in') &&
        (head.contains('gap') || head.contains('blank'));
  }

  // Stem-এর স্পষ্ট ধরন section নম্বরের আগে (bw): Q2 label-এ
  // True/False item Answering নয়, Vocabulary Q4-এই।
  if (stem.contains('true') && stem.contains('false')) {
    for (final String slot in slots) {
      if (slot.contains('True/False')) return slot;
    }
    if (c >= 6 && c <= 8 && !unseen) return null;
  }
  if (stem.contains('synonym') || stem.contains('antonym')) {
    for (final String slot in slots) {
      if (slot.contains('Vocabulary')) return slot;
    }
  }
  if (section.isNotEmpty) {
    if (c == 11 && (section == 'Q1A' || section == 'Q1B')) {
      return section == 'Q1A' ? 'Q1 · MCQ' : 'Q1 · Answering Questions';
    }
    // HSC Q2/Q3 কখনো Q2A জাতীয় নামে আসে।
    final RegExpMatch? m = RegExp(r'^(Q\d+)').firstMatch(section);
    if (m != null) return bySection(m.group(1)!);
    // Q-নম্বর ছাড়া section নাম: স্পষ্ট Gap / Information
    // Transfer / Summary item ভেতরে আসবে, বাকি
    // pattern-বাইরের প্রশ্ন লুকানো (Q8/Q9 Seen-এ নয়)।
    if (gapLike()) return gapSlot();
    final String secLow = section.toLowerCase();
    if (secLow.contains('informationtransfer') ||
        secLow.contains('completethetable') ||
        type == 'table') {
      for (final String slot in slots) {
        if (slot.contains('Information')) return slot;
      }
    }
    if (secLow.contains('summary')) {
      for (final String slot in slots) {
        if (slot.contains('Summary')) return slot;
      }
    }
    return null;
  }
  // Section না থাকলে ধরন দেখে pattern slot-এ বসানো।
  final dynamic options = q['options'];
  if (type == 'mcq' || (options is List && options.isNotEmpty)) {
    return bySection('Q1');
  }
  if (stem.contains('summary') || type.contains('summary')) {
    for (final String slot in slots) {
      if (slot.contains('Summary')) return slot;
    }
    return null;
  }
  if (stem.contains('information transfer') ||
      stem.contains('complete the table') ||
      type == 'table') {
    for (final String slot in slots) {
      if (slot.contains('Information') || slot.contains('Flow Chart')) {
        return slot;
      }
    }
    return null;
  }
  if (gapLike()) return gapSlot();
  if (stem.contains('true') && stem.contains('false')) {
    for (final String slot in slots) {
      if (slot.contains('True/False')) return slot;
    }
    return null;
  }
  if (stem.contains('synonym') || stem.contains('antonym')) {
    for (final String slot in slots) {
      if (slot.contains('Vocabulary')) return slot;
    }
    return null;
  }
  // Answering slot থাকলেই সাধারণ short সেখানে যাবে।
  for (final String slot in slots) {
    if (slot.contains('Answering')) return slot;
  }
  return null;
}

String _passageQuestionGroup(Map<dynamic, dynamic> q) {
  final String type = _pStr(q, <String>['type']).toLowerCase();
  final String section = _pStr(q, <String>['section', 'questionNo'])
      .toUpperCase()
      .replaceAll(' ', '');
  final String stem = _pStr(q, <String>['stem', 'question']).toLowerCase();
  final dynamic options = q['options'];
  if (type == 'mcq' ||
      section == 'Q1' ||
      (options is List && options.isNotEmpty)) {
    return 'MCQ';
  }
  if (type.contains('summary') || stem.contains('summary')) {
    return 'Summary';
  }
  if (type.contains('gap') ||
      type.contains('fill') ||
      stem.contains('fill in the gap')) {
    return 'Fill in the gaps';
  }
  if (type.contains('vocab') ||
      stem.contains('synonym') ||
      stem.contains('antonym')) {
    return 'Vocabulary';
  }
  if (type == 'short') return 'Short Answer';
  return tr('অন্যান্য প্রশ্ন', 'Other Questions');
}

/// Passage প্রশ্নে পরীক্ষার sample count (akter, 2026-12-26):
/// Q1 MCQ sample সংখ্যা পর্যন্ত প্রথমে, বাকি Extra ভাঁজে।
@visibleForTesting
int passageSampleCount(int classNo, String group, String section) {
  final int c = normalizeClassNo(classNo);
  if (group.contains('MCQ')) {
    if (c >= 6 && c <= 9) return 7;
    if (c == 11) return 5;
    return 0;
  }
  if (group.contains('Stories')) return 8;
  // Poems Q8 (akter, 2026-12-27-ba): board/sample format
  // a–h, any five — sample 8, বাকি Extra fold-এ। HSC
  // Theme of Poem আলাদা (আগের মতোই)।
  if (group.contains('Poem') && !group.contains('Theme')) return 8;
  if (group.contains('Answering') && c >= 6 && c <= 11) return 5;
  if (group.contains('Poem')) return 7;
  return 0;
}

/// Q1/Q2-এর item label পরীক্ষার মতো a, b, c… (z-এর পর
/// aa, ab…), যাতে Extra খুললেও ক্রম বোঝা যায়।
@visibleForTesting
String passageItemLabel(int position) {
  int n = position;
  String out = '';
  do {
    out = String.fromCharCode(97 + (n % 26)) + out;
    n = (n ~/ 26) - 1;
  } while (n >= 0);
  return '($out)';
}

@visibleForTesting
String passageGroupHeading(int classNo, String group, String section) => group;

/// English 1st Paper (Class 6–HSC)-এর ভেতরে Practice +
/// প্রশ্ন বানানো দুই জায়গাতেই Passage entry। Pack সূত্রের মতো
/// file storage থেকে একবার download, তারপর offline cache।
/// ভেতরের সাজ: chapter → lesson (শুধু passage আছে এমন) →
/// passage → অর্থ → word meaning → প্রশ্ন।
class EnglishPassageEntry extends StatefulWidget {
  const EnglishPassageEntry({
    super.key,
    required this.classNo,
    required this.subject,
    required this.makeMode,
    this.targetSetId,
    this.autoOpenPoems = false,
  });
  final int classNo;
  final String subject;
  final bool makeMode;
  final String? targetSetId;
  final bool autoOpenPoems;
  @override
  State<EnglishPassageEntry> createState() => _EnglishPassageEntryState();
}

class _EnglishPassageEntryState extends State<EnglishPassageEntry> {
  bool _cached = false;
  bool _updateAvailable = false;
  bool _busy = false;
  String? _errorCode;
  String? _errorBn;
  String? _errorEn;
  bool _lastUnseen = false;

  @override
  void initState() {
    super.initState();
    _checkCache();
    if (widget.autoOpenPoems) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(poems: true));
    }
  }

  String get _destName =>
      'passage_${passagePackPath(widget.classNo, widget.subject).replaceAll('/', '_')}';

  // Round -p: passage খোলা engine queue / বড় prefs XML-এর
  // ওপর নির্ভর নয়। আগের পথে prefs getInstance, stale
  // .part/queue job, dialog dispose — যেকোনো একটা generic
  // PERR ছুড়লেই Seen/Unseen আটকে যেত, server-এ pack
  // থাকলেও। এখন: pack file -> memory -> সরাসরি HTTP
  // download (retry + byte-count যাচাই) -> isolate parse।
  static final Map<String, String> _passageMemoryCache = <String, String>{};
  static final Map<String, List<Map<dynamic, dynamic>>> _parsedCache =
      <String, List<Map<dynamic, dynamic>>>{};

  Future<List<Map<dynamic, dynamic>>> _parseOnce(String json) async {
    try {
      return await compute(parsePassagesJson, json);
    } catch (_) {
      return parsePassagesJson(json);
    }
  }

  Future<int> _countSafe(String? json) async {
    if (json == null || json.isEmpty) return 0;
    try {
      return await compute(passageCountInJson, json);
    } catch (_) {
      // Isolate ব্যর্থ হলেও passage আটকাবে না।
      return passageCountInJson(json);
    }
  }

  Future<String> _downloadDirect(PackDownloadProgress? onProgress) async {
    final String path = passagePackPath(widget.classNo, widget.subject);
    Object? last;
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final Uri uri = Uri.parse(
            '$kSupabaseUrl/storage/v1/object/public/examelia-formulas/$path'
            '?v=${DateTime.now().millisecondsSinceEpoch}');
        final http.Client client = http.Client();
        try {
          final http.Request request = http.Request('GET', uri)
            ..headers['apikey'] = kSupabaseAnonKey;
          final http.StreamedResponse response =
              await client.send(request).timeout(const Duration(seconds: 30));
          if (response.statusCode != 200) {
            throw StateError('DL-HTTP-${response.statusCode}');
          }
          final int? total = response.contentLength;
          final List<int> bytes = <int>[];
          onProgress?.call(0, total);
          await for (final List<int> chunk
              in response.stream.timeout(const Duration(seconds: 45))) {
            bytes.addAll(chunk);
            onProgress?.call(bytes.length, total);
          }
          if (bytes.isEmpty) throw StateError('DL-EMPTY');
          if (total != null && bytes.length != total) {
            throw StateError('DL-TRUNCATED-${bytes.length}/$total');
          }
          final String json;
          try {
            json = utf8.decode(bytes);
          } catch (_) {
            throw StateError('DL-PARSE');
          }
          if (!json.contains('passage')) throw StateError('DL-PARSE');
          return json;
        } finally {
          client.close();
        }
      } catch (e) {
        last = e;
        final String m = e.toString();
        // 404 হলে retry করে লাভ নেই।
        if (m.contains('DL-HTTP-404')) rethrow;
        if (attempt < 2) {
          await Future<void>.delayed(
              Duration(milliseconds: 600 * (attempt + 1)));
        }
      }
    }
    final String m = '${last ?? ''}';
    if (m.contains('DL-')) throw StateError(m);
    throw StateError('DL-NET');
  }

  Future<void> _checkCache() async {
    bool cached = _parsedCache.containsKey(_destName) ||
        _passageMemoryCache.containsKey(_destName);
    if (!cached && packFilesSupported) {
      try {
        cached = await packFileLength(_destName)
                .timeout(const Duration(seconds: 3)) >
            0;
      } catch (_) {}
    }
    if (mounted && cached != _cached) setState(() => _cached = cached);
    if (cached) unawaited(_checkPassageUpdate());
  }

  /// Server pack-এর আকার cache-এর চেয়ে বদলে গেলে নতুন
  /// passage/প্রশ্ন যোগ হয়েছে (akter, 2026-12-26) — তখন
  /// চোখে পড়া রঙিন notice: "নতুন প্রশ্ন যোগ হয়েছে —
  /// আবার download করো"। শুধু HEAD, পুরো pack নামে না।
  Future<void> _checkPassageUpdate() async {
    try {
      int localLen = 0;
      if (packFilesSupported) {
        localLen =
            await packFileLength(_destName).timeout(const Duration(seconds: 3));
      }
      if (localLen <= 0) {
        final String? mem = _passageMemoryCache[_destName];
        if (mem != null && mem.isNotEmpty) localLen = utf8.encode(mem).length;
      }
      if (localLen <= 0) return;
      final String path = passagePackPath(widget.classNo, widget.subject);
      final http.Response r = await http.head(
        Uri.parse('$kSupabaseUrl/storage/v1/object/public/'
            'examelia-formulas/$path'),
        headers: <String, String>{'apikey': kSupabaseAnonKey},
      ).timeout(const Duration(seconds: 6));
      final int serverLen =
          int.tryParse(r.headers['content-length'] ?? '') ?? 0;
      if (mounted && serverLen > 0 && serverLen != localLen) {
        setState(() => _updateAvailable = true);
      }
    } catch (_) {}
  }

  /// নতুন প্রশ্ন এলে চোখে পড়া notice (akter, 2026-12-26):
  /// আগের ছোট "Passage আপডেট" লেখা চোখে পড়ত না।
  Widget _newQuestionsBanner() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: kAmberSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kAmber, width: 1.8),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.new_releases, color: kAmber, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(tr('নতুন প্রশ্ন যোগ হয়েছে!', 'New questions added!'),
                      style: TextStyle(
                          color: kInk,
                          fontSize: 16,
                          fontWeight: FontWeight.w900)),
                  Text(
                      tr('আবার download করলে নতুনগুলোও পেয়ে যাবে।',
                          'Download again to get the new ones too.'),
                      style: TextStyle(color: kMuted, fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _open(forceDownload: true, unseen: _lastUnseen),
              icon: const Icon(Icons.download, size: 18),
              label: Text(tr('আবার download করো', 'Download again')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(
      {bool forceDownload = false,
      bool unseen = false,
      bool poems = false}) async {
    if (_busy) return;
    _lastUnseen = unseen;
    setState(() {
      _busy = true;
      _errorCode = null;
      _errorBn = null;
      _errorEn = null;
    });
    try {
      List<Map<dynamic, dynamic>>? passages =
          forceDownload ? null : _parsedCache[_destName];
      String? json;
      if (passages == null && !forceDownload) {
        json = _passageMemoryCache[_destName];
        if (json == null || json.isEmpty) {
          try {
            json = await AuthController.instance
                .readDownloadedPackFile(_destName)
                .timeout(const Duration(seconds: 5));
          } catch (_) {
            json = null;
          }
        }
        if (json != null && json.isNotEmpty) {
          passages = await _parseOnce(json);
          if (passages.isEmpty) passages = null;
        }
      }
      if (passages == null) {
        json = mounted
            ? await showFilePackDownloading<String>(
                context,
                tr('Passage', 'Passages'),
                (PackDownloadProgress onProgress) =>
                    _downloadDirect(onProgress),
              )
            : await _downloadDirect(null);
        passages = await _parseOnce(json);
        if (passages.isEmpty) throw StateError('DL-PARSE');
        _passageMemoryCache[_destName] = json;
        unawaited(() async {
          try {
            if (packFilesSupported) {
              await writePackFileAtomic(_destName, json!);
            }
          } catch (_) {}
        }());
        if (mounted) setState(() => _cached = true);
      }
      _parsedCache[_destName] = passages;
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PassagePackScreen(
          classNo: widget.classNo,
          subject: widget.subject,
          passages: passages!,
          makeMode: widget.makeMode,
          targetSetId: widget.targetSetId,
          initialUnseen: unseen,
          initialPoems: poems,
        ),
      ));
    } catch (e) {
      if (mounted) {
        final (String code, String bn, String en) = passagePackErrorInfo(e);
        setState(() {
          _errorCode = code;
          _errorBn = bn;
          _errorEn = en;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _errorRow() {
    if (_errorCode == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '${tr(_errorBn ?? '', _errorEn ?? '')} (${_errorCode!})',
              style: TextStyle(color: kBad, fontSize: 12.5, height: 1.4),
            ),
          ),
          TextButton.icon(
            onPressed: _busy
                ? null
                : () => _open(forceDownload: true, unseen: _lastUnseen),
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(tr('আবার চেষ্টা করো', 'Retry')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isSsc = normalizeClassNo(widget.classNo) == 9;
    // HSC English 1st pattern-এ Unseen Passage নেই (Q4 Cloze,
    // Q5 Cloze, Q6 Rearranging আলাদা category) — তাই HSC-তে
    // Unseen box দেখানো হবে না, শুধু Seen (akter, 2026-12-26)।
    final bool isHsc = normalizeClassNo(widget.classNo) == 11;
    // Class 1-5: Seen/Unseen নয়, Unit অনুযায়ী passage
    // (akter, ২০২৬-১২-২৫)।
    final bool unitMode = normalizeClassNo(widget.classNo) <= 5;
    if (!unitMode) {
      // English 1st Class 6+: শুধু Seen | Unseen দুই box
      // (akter, ২০২৬-১২-২৫) — পুরনো download-passage card
      // নয়। Tap করলেই pack load/download হয়ে ওই ভাগ খুলবে।
      // Seen/Unseen পাশাপাশি ছোট box নয় (akter, 2026-12-26):
      // Matching/Rearranging-এর মতো row box, কিন্তু উচ্চতা
      // দ্বিগুণ (দুই-তিন লাইন), দুটোই হুবহু এক মাপের।
      Widget box(String label, String sub, bool unseen) => SizedBox(
            height: 112,
            width: double.infinity,
            child: InkWell(
              onTap: _busy ? null : () => _open(unseen: unseen),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: BoxDecoration(
                  color: kSurface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: kPrimary, width: 1.8),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: kSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.menu_book, color: kPrimary, size: 30),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(label,
                              style: TextStyle(
                                  color: kInk,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text(sub,
                              style: TextStyle(color: kMuted, fontSize: 13)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: kPrimary, size: 28),
                  ],
                ),
              ),
            ),
          );
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          children: <Widget>[
            box(
                isSsc ? 'Seen Passage · Q1–Q3' : 'Seen Passage',
                widget.makeMode
                    ? tr('Passage বেছে তার প্রশ্ন select করো',
                        'Choose a passage, then select its questions')
                    : isSsc
                        ? 'MCQ · Answering · Gap Filling'
                        : tr('Chapter → Lesson → Passage',
                            'Chapter → Lesson → Passage'),
                false),
            if (!isHsc) ...<Widget>[
              const SizedBox(height: 10),
              box(
                  isSsc ? 'Unseen Passage · Q4–Q5' : 'Unseen Passage',
                  widget.makeMode
                      ? tr('Passage বেছে তার প্রশ্ন select করো',
                          'Choose a passage, then select its questions')
                      : isSsc
                          ? 'Information Transfer · Summary'
                          : tr('Passage · অর্থ · Word Meaning',
                              'Passage · Meaning · Word Meaning'),
                  true),
            ],
            _errorRow(),
            if (_busy) ...<Widget>[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ] else if (_updateAvailable)
              _newQuestionsBanner()
            else if (_cached)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _open(forceDownload: true),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: Text(tr('Passage আপডেট', 'Update passages')),
                ),
              ),
          ],
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.menu_book, color: kPrimary, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                          tr('Passage · অর্থ · Word Meaning',
                              'Passage · Meaning · Word Meaning'),
                          style: TextStyle(
                              color: kInk,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900)),
                      const SizedBox(height: 2),
                      Text(
                          unitMode
                              ? tr(
                                  'Unit → Passage · বাংলা অর্থ · শব্দার্থ table · একবার download করলেই offline',
                                  'Unit → Passage · Bangla meaning · word-meaning table · download once, read offline')
                              : isSsc
                                  ? tr(
                                      'Chapter → Lesson → Passage · Part A Reading ৭০ + Part B Writing ৩০ = ১০০ নম্বর · একবার download করলেই offline',
                                      'Chapter → Lesson → Passage · Part A Reading 70 + Part B Writing 30 = 100 marks · download once, read offline')
                                  : tr(
                                      'Chapter → Lesson → Passage · একবার download করলেই offline',
                                      'Chapter → Lesson → Passage · download once, read offline'),
                          style: TextStyle(color: kMuted, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (_busy)
                  const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                else if (_cached)
                  IconButton(
                    tooltip: tr('আপডেট', 'Update'),
                    icon: const Icon(Icons.refresh, size: 19),
                    onPressed: () => _open(forceDownload: true),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _busy ? null : () => _open(),
                icon: Icon(_cached ? Icons.menu_book : Icons.download),
                label: Text(_cached
                    ? (unitMode
                        ? tr('Unit বেছে Passage পড়ো (offline)',
                            'Choose a unit and read passages (offline)')
                        : tr('Chapter বেছে Passage পড়ো (offline)',
                            'Choose a chapter and read passages (offline)'))
                    : tr('Passage download করো', 'Download passages')),
              ),
            ),
            _errorRow(),
          ],
        ),
      ),
    );
  }
}

/// Class 1 English guide সাজানো (akter-এর দেওয়া guide,
/// 2026 NCTB বইয়ের সঙ্গে মিলিয়ে যাচাই করা, 2026-12-25):
/// Unit 1 Greetings and Farewells, Unit 2 Alphabet and
/// Numbers (Lesson 1-7 / 8-14 / 15-21), Unit 3 Classroom
/// Instructions, Unit 4 Questions and Answers, Unit 5
/// Rhymes and Sounds। Class 2 guide এখনো আসেনি — এলে
/// একইভাবে বসবে, এখন কিছু বানানো হয়নি।
class ClassOneEnglishGuideCard extends StatelessWidget {
  const ClassOneEnglishGuideCard(
      {super.key, required this.classNo, this.onUnit});
  final int classNo;
  final void Function(String unit)? onUnit;

  @override
  Widget build(BuildContext context) {
    // Class 2 (2026 NCTB, 10 Unit / 51 Lesson, akter
    // 2026-12-25): guide model অনুযায়ী একই Unit সাজানো।
    final List<(String, String)> units = normalizeClassNo(classNo) == 2
        ? const <(String, String)>[
            ('Unit 1', 'Greetings, Introductions and Farewells'),
            ('Unit 2', 'Alphabet, Words and Numbers'),
            ('Unit 3', 'Commands, Instructions and Requests'),
            ('Unit 4', 'Asking and Answering Questions'),
            ('Unit 5', 'Days of the Week'),
            ('Unit 6', "Let's Play with Sounds"),
            ('Unit 7', 'Colours, Shapes and Signs'),
            ('Unit 8', 'My Family, Friends and Myself'),
            ('Unit 9', 'Animals and Birds'),
            ('Unit 10', 'Story Time'),
          ]
        : const <(String, String)>[
            ('Unit 1', 'Greetings and Farewells'),
            ('Unit 2', 'Alphabet and Numbers'),
            ('Unit 3', 'Classroom Instructions'),
            ('Unit 4', 'Questions and Answers'),
            ('Unit 5', 'Rhymes and Sounds'),
          ];
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(tr('বইয়ের Unit অনুযায়ী', 'By textbook Unit'),
                style: TextStyle(
                    color: kInk, fontSize: 16.5, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            for (final (String unit, String name) in units)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: onUnit == null ? null : () => onUnit!(unit),
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: kPrimary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(unit,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 12.5)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          name +
                              (normalizeClassNo(classNo) == 1 &&
                                      unit == 'Unit 2'
                                  ? '  (Lesson 1-7 · 8-14 · 15-21)'
                                  : ''),
                          style: TextStyle(
                              color: kInk,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (onUnit != null)
                        Icon(Icons.chevron_right, color: kMuted, size: 20),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Passage-এর ধরন: pack-এর kind field; না থাকলে chapter/
/// title দেখে অনুমান (unseen/model test নাম থাকলে unseen)।
///
/// Poem lesson (akter, 2026-12-27-au): Seen pack-এ kind
/// 'seen'/ফাঁকা থাকলেও poem lesson (যেমন Ch1L3 'O Me O
/// Life', Chapter 11-এর poem) Seen Q1–Q3 তালিকায় নয় —
/// ওগুলো Q8 Poems-এর। তাই শুধু kind=='poem' নয়: type/
/// category/section/chapter/unit/lesson/title-এ poem/
/// poetry/কবিতা, পরিচিত NCTB poem-এর title, অথবা ভেতরের
/// প্রশ্নের বেশিরভাগই Q8/poem-section হলে poem ধরা হবে।
/// Explicit unseen kind থাকলে unseen-ই থাকবে (unseen
/// passage-এর title-এ poem শব্দ থাকলেই Poems-এ যাবে না)।
@visibleForTesting
bool passageIsPoem(Map<dynamic, dynamic> p) {
  final String kind =
      _pStr(p, <String>['kind', 'passageType']).toLowerCase().trim();
  if (kind == 'poem' || kind.contains('poetry')) return true;
  if (kind.contains('unseen')) return false;
  final String typeHay = <String>[
    _pStr(p, <String>['type', 'category', 'section', 'questionNo']),
  ].join(' ').toLowerCase();
  if (typeHay.contains('poem') || typeHay.contains('poetry')) return true;
  final String title = _pStr(p, <String>['title', 'name']);
  final String hay = <String>[
    _passageChapter(p),
    _passageLesson(p),
    _pStr(p, <String>['chapter', 'unit', 'lesson']),
    title,
  ].join(' ').toLowerCase();
  if (hay.contains('poem') || hay.contains('poetry') || hay.contains('কবিতা')) {
    return true;
  }
  // পরিচিত NCTB poem title (kind/title-এ poem শব্দ নেই):
  // punctuation বাদ দিয়ে মিলিয়ে দেখা, যাতে 'O Me! O Life!'
  // আর 'O Me O Life' একই হয়।
  String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final String normTitle = norm(title);
  final String normHay = norm(hay);
  const List<String> knownPoems = <String>[
    'o me o life',
    'hold fast to dreams',
    'i died for beauty',
    'time you old gypsy man',
    'the sands of dee',
    'september 1 1939',
    'ozymandias',
    'i wandered lonely as a cloud',
    'she walks in beauty',
    'a dream within a dream',
    'what is this life',
    'the lake isle of innisfree',
    'stopping by woods on a snowy evening',
    'mother to son',
    'still i rise',
    'the road not taken',
    'my heart leaps up',
    'to daffodils',
    'shall i compare thee',
    'because i could not stop for death',
    'the tyger',
    'a poison tree',
    'the schoolboy',
    'rain in summer',
    'dreams deferred',
  ];
  for (final String known in knownPoems) {
    if (normTitle == known || normHay.contains(known)) return true;
  }
  // ভেতরের প্রশ্নই প্রমাণ: বেশিরভাগ প্রশ্ন Q8 section-এর
  // বা chapter/type/stem-এ poem/poet থাকলে এটা poem pack
  // (Seen Q1–Q3 passage-এ Q8 প্রশ্ন সংখ্যাগরিষ্ঠ হয় না)।
  final dynamic qs = p['questions'];
  if (qs is List && qs.length >= 2) {
    int poemQs = 0;
    int total = 0;
    for (final dynamic q in qs) {
      if (q is! Map) continue;
      total++;
      final String sec = _pStr(q, <String>['section', 'questionNo'])
          .toUpperCase()
          .replaceAll(RegExp(r'[\s.]'), '');
      final String qMeta =
          _pStr(q, <String>['chapter', 'type', 'category']).toLowerCase();
      final String qStem = _pStr(q, <String>['stem', 'question']).toLowerCase();
      if (sec == 'Q8' ||
          qMeta.contains('poem') ||
          qStem.contains('the poem') ||
          qStem.contains('this poem')) {
        poemQs++;
      }
    }
    if (total >= 2 && poemQs * 2 > total) return true;
  }
  return false;
}

bool _passageIsUnseen(Map<dynamic, dynamic> p) {
  final String kind = _pStr(p, <String>['kind', 'passageType']).toLowerCase();
  if (kind.contains('unseen')) return true;
  if (kind.contains('seen')) return false;
  final String hay =
      '${_passageChapter(p)} ${_pStr(p, <String>['title', 'name'])}'
          .toLowerCase();
  return hay.contains('unseen') || hay.contains('model test');
}

/// Seen chapter-এর দেখানোর নাম: Unit 3 -> Chapter 3
/// (akter, 2026-12-25: অধ্যায়/Unit নয়, Chapter 1, 2, 3)।
String _seenChapterLabel(String chapter) {
  final List<int>? n = chapterNumberKey(chapter);
  if (n != null && n.isNotEmpty) return 'Chapter ${n.first}';
  return chapter;
}

/// Passage screen-এর ওপরে Model Test 1 / Q1 / Set 1
/// জাতীয় label একদম নয় (akter 2026-12-26) — শুধু
/// board ছোট নাম + সাল label থাকবে।
String cleanPassageHead(String raw) {
  // "Salman Khan (Model Test 01 unseen passage)" — আগে
  // 'model test' থাকলেই পুরো অংশ ফেলে দেওয়া হতো, তাই
  // Unseen তালিকার row-তে লেখাই দেখাত না (akter,
  // build 171-এর ছবি)। এখন শুধু বন্ধনীর model-test
  // অংশটা বাদ, আসল title থাকে; কখনোই ফাঁকা নয়।
  String stripModel(String part) {
    String out = part.replaceAll(
        RegExp(r'\s*\([^)]*(model test|model question)[^)]*\)',
            caseSensitive: false),
        '');
    out = out.replaceAll(
        RegExp(r'\s*[-–—:]?\s*(model test|model question)\s*\d*.*$',
            caseSensitive: false),
        '');
    return out.trim();
  }

  final List<String> keep = <String>[];
  for (final String part in raw.split('·')) {
    final String cleaned = stripModel(part.trim());
    final String low = cleaned.toLowerCase();
    if (cleaned.isEmpty) continue;
    if (RegExp(r'^q\.?\s*\d+$').hasMatch(low) ||
        RegExp(r'^set\s*\d+$').hasMatch(low) ||
        RegExp(r'^question\s*\d+$').hasMatch(low)) continue;
    keep.add(cleaned);
  }
  if (keep.isNotEmpty) return keep.join(' · ');
  final String fallback = stripModel(raw.trim());
  return fallback.isNotEmpty ? fallback : raw.trim();
}

List<String> passageBoardLabels(Map<dynamic, dynamic> p) {
  final List<String> out = <String>[];
  void add(Map<dynamic, dynamic> m) {
    final String board = _pStr(m, <String>['board']);
    if (board.isEmpty) return;
    final String short = boardShortName(board);
    if (short.isEmpty) return;
    final String year = _pStr(m, <String>['year']);
    final String label = year.isEmpty ? short : '$short $year';
    if (!out.contains(label)) out.add(label);
  }

  add(p);
  final dynamic qs = p['questions'];
  if (qs is List) {
    for (final dynamic q in qs) {
      if (q is Map) add(q);
    }
  }
  return out;
}

/// প্রথম ধাপ (akter, 2026-12-25): Seen Passage | Unseen
/// Passage পাশাপাশি দুই box — Home-এর দুই section-এর মতো,
/// যেটায় tap সেটা enable/highlight, শুধু সেটারই তালিকা।
/// Seen: Chapter 1, 2, 3 -> Lesson -> passage। Unseen:
/// title/প্রথম line দিয়ে তালিকা, ভেতরে একই
/// passage/অর্থ/word meaning/প্রশ্ন।
class PassagePackScreen extends StatefulWidget {
  const PassagePackScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.passages,
    required this.makeMode,
    this.targetSetId,
    this.initialUnseen = false,
    this.initialPoems = false,
  });
  final int classNo;
  final String subject;
  final List<Map<dynamic, dynamic>> passages;
  final bool makeMode;
  final String? targetSetId;
  final bool initialUnseen;
  final bool initialPoems;

  @override
  State<PassagePackScreen> createState() => _PassagePackScreenState();
}

class _PassagePackScreenState extends State<PassagePackScreen> {
  // HSC-তে Unseen Passage নেই — initialUnseen এলেও Seen-ই খুলবে।
  late bool _unseen =
      widget.initialUnseen && normalizeClassNo(widget.classNo) != 11;
  late bool _poems = widget.initialPoems;
  late final bool isHsc = normalizeClassNo(widget.classNo) == 11;
  // Grouping একবারই initState-এ: আগে প্রতি rebuild-এ পুরো
  // pack আবার scan হতো (SSC ১০৯ passage)।
  late final bool unitMode = normalizeClassNo(widget.classNo) <= 5;
  late final List<Map<dynamic, dynamic>> _all = widget.passages;
  // Matching/Poem/Rearranging entry passage নয় — ওগুলো
  // নিজের Q-section-এ (Q8/Q9/Q10) যাবে, Seen/Unseen
  // তালিকায় ঢুকবে না (akter, build 171)। Data থাকে।
  bool isPassageEntry(Map<dynamic, dynamic> p) {
    final String kind = _pStr(p, <String>['kind', 'passageType']).toLowerCase();
    // Poem lesson kind='seen' হলেও Seen Q1–Q3 তালিকায় নয়
    // (passageIsPoem generic detection) — Q8 Poems-এ যাবে।
    if (passageIsPoem(p)) return false;
    return !const <String>['matching', 'poem', 'rearranging', 'story']
        .contains(kind);
  }

  late final List<Map<dynamic, dynamic>> seen = <Map<dynamic, dynamic>>[
    for (final Map<dynamic, dynamic> p in _all)
      if (isPassageEntry(p) && (unitMode || !_passageIsUnseen(p))) p,
  ];
  late final List<Map<dynamic, dynamic>> unseen = unitMode
      ? const <Map<dynamic, dynamic>>[]
      : <Map<dynamic, dynamic>>[
          for (final Map<dynamic, dynamic> p in _all)
            if (isPassageEntry(p) && _passageIsUnseen(p)) p,
        ];
  late final List<Map<dynamic, dynamic>> poems = <Map<dynamic, dynamic>>[
    for (final Map<dynamic, dynamic> p in _all)
      if (passageIsPoem(p)) p,
  ];
  late final Map<String, List<Map<dynamic, dynamic>>> byChapter =
      _groupByChapter();
  late final List<String> chapters = sortChapterNames(byChapter.keys);

  Map<String, List<Map<dynamic, dynamic>>> _groupByChapter() {
    final Map<String, List<Map<dynamic, dynamic>>> out =
        <String, List<Map<dynamic, dynamic>>>{};
    for (final Map<dynamic, dynamic> p in seen) {
      final String chapter = _passageChapter(p);
      out
          .putIfAbsent(chapter.isEmpty ? 'অন্যান্য' : chapter,
              () => <Map<dynamic, dynamic>>[])
          .add(p);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    // ভেতরের Seen/Unseen-ও একই row box, এক মাপ, দ্বিগুণ
    // উচ্চতা (akter, 2026-12-26) — পাশাপাশি ছোট box নয়।
    Widget box(String label, int count, bool selected, VoidCallback onTap) {
      return SizedBox(
        height: 112,
        width: double.infinity,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: selected ? kPrimary : kSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: selected ? kPrimary : kBorder,
                  width: selected ? 2 : 1.4),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color:
                        selected ? kOnPrimary.withValues(alpha: 0.18) : kSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.menu_book,
                      color: selected ? kOnPrimary : kPrimary, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label,
                          style: TextStyle(
                              color: selected ? kOnPrimary : kInk,
                              fontSize: 18,
                              fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(
                          label == 'Poems'
                              ? tr('${numStr(count)}টি poem', '$count poems')
                              : tr('${numStr(count)}টি passage',
                                  '$count passages'),
                          style: TextStyle(
                              color: selected
                                  ? kOnPrimary.withValues(alpha: 0.85)
                                  : kMuted,
                              fontSize: 13)),
                    ],
                  ),
                ),
                if (selected)
                  Icon(Icons.check_circle, color: kOnPrimary, size: 26)
                else
                  Icon(Icons.chevron_right, color: kPrimary, size: 28),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: kBg,
      bottomNavigationBar: widget.makeMode
          ? selectionCreateBar(context,
              classNo: widget.classNo,
              subject: widget.subject,
              targetSetId: widget.targetSetId)
          : null,
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(_poems
            ? 'Poems'
            : _unseen
                ? 'Unseen Passage'
                : tr('Passage বেছে নাও', 'Choose a passage')),
        actions: <Widget>[themeModeTopButton(), fontSizeTopButton()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          // Lazy: unseen ৭৩টা card একসঙ্গে নয়, header item 0।
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            itemCount: 1 +
                (_poems
                    ? (poems.isEmpty ? 1 : poems.length)
                    : !_unseen
                        ? (chapters.isEmpty ? 1 : chapters.length)
                        : (unseen.isEmpty ? 1 : unseen.length)),
            itemBuilder: (BuildContext context, int rawI) {
              if (rawI == 0) {
                if (unitMode) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    children: <Widget>[
                      box(
                          'Seen Passage',
                          seen.length,
                          !_unseen && !_poems,
                          () => setState(() {
                                _unseen = false;
                                _poems = false;
                              })),
                      if (!isHsc) ...<Widget>[
                        const SizedBox(height: 10),
                        box(
                            'Unseen Passage',
                            unseen.length,
                            _unseen && !_poems,
                            () => setState(() {
                                  _unseen = true;
                                  _poems = false;
                                })),
                      ],
                      const SizedBox(height: 10),
                      box('Poems', poems.length, _poems,
                          () => setState(() => _poems = true)),
                    ],
                  ),
                );
              }
              final int i = rawI - 1;
              if (!_unseen && !_poems) {
                if (chapters.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        unitMode
                            ? tr(
                                'এই class-এর passage এখনো আপলোড হয়নি — শীঘ্রই আসবে।',
                                'Passages for this class are not uploaded yet — coming soon.')
                            : tr('Seen passage এখনো আপলোড হয়নি।',
                                'No seen passage uploaded yet.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kMuted, height: 1.5)),
                  );
                }
                final String chapter = chapters[i];
                return RepaintBoundary(
                  child: Card(
                    child: ListTile(
                      leading: Icon(Icons.library_books, color: kPrimary),
                      title: Text(
                          unitMode ? chapter : _seenChapterLabel(chapter),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      // খুললে যত lesson দেখা যাবে ঠিক ততই
                      // (poem lesson Seen-এ নেই, text-ছাড়া
                      // entry-ও নয়)।
                      subtitle: Text(tr(
                          '${numStr(byChapter[chapter]!.where(_hasPassageText).length)}টি lesson',
                          '${byChapter[chapter]!.where(_hasPassageText).length} lessons')),
                      trailing: Icon(Icons.chevron_right, color: kMuted),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PassageLessonScreen(
                            classNo: widget.classNo,
                            subject: widget.subject,
                            chapter:
                                unitMode ? chapter : _seenChapterLabel(chapter),
                            passages: byChapter[chapter]!,
                            makeMode: widget.makeMode,
                            targetSetId: widget.targetSetId,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }
              if (_poems) {
                if (poems.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        tr('Poem এখনো আপলোড হয়নি।', 'No poem uploaded yet.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kMuted, height: 1.5)),
                  );
                }
                final Map<dynamic, dynamic> poem = poems[i];
                final String title =
                    cleanPassageHead(_pStr(poem, <String>['title', 'name']));
                return RepaintBoundary(
                  child: StatefulBuilder(
                    builder: (BuildContext context, StateSetter setRow) => Card(
                      child: ListTile(
                        leading: widget.makeMode
                            ? passageSelectCheckbox(
                                classNo: widget.classNo,
                                subject: widget.subject,
                                passage: poem,
                                onChanged: () => setRow(() {}),
                              )
                            : Icon(Icons.menu_book_outlined, color: kPrimary),
                        subtitle: widget.makeMode
                            ? Text(tr(
                                'Poem select করলে প্রশ্নপত্রে যাবে · ${numStr(passageSelectedCount(poem, widget.classNo, Store.instance.selectedIds))}/${numStr(passageEffectiveTotal(poem, widget.classNo))}টি প্রশ্ন select করা',
                                'Select the poem to include it in the paper · ${passageSelectedCount(poem, widget.classNo, Store.instance.selectedIds)}/${passageEffectiveTotal(poem, widget.classNo)} questions selected'))
                            : null,
                        title: Text(
                            title.isEmpty
                                ? tr('Poem ${numStr(i + 1)}', 'Poem ${i + 1}')
                                : title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: kInk, fontWeight: FontWeight.w800)),
                        trailing: Icon(Icons.chevron_right, color: kMuted),
                        // ভেতরে select করে ফিরলে count আবার
                        // হিসাব হবে — পুরোনো ০-তে আটকে নয়।
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PassageReadingScreen(
                                classNo: widget.classNo,
                                subject: widget.subject,
                                passage: poem,
                                makeMode: widget.makeMode,
                                targetSetId: widget.targetSetId,
                              ),
                            ),
                          );
                          setRow(() {});
                        },
                      ),
                    ),
                  ),
                );
              }
              if (unseen.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                      tr('Unseen passage এখনো আপলোড হয়নি।',
                          'No unseen passage uploaded yet.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kMuted, height: 1.5)),
                );
              }
              // Tap-এ শুধু এই row rebuild, পুরো তালিকা নয়।
              return RepaintBoundary(
                child: StatefulBuilder(
                  builder: (BuildContext context, StateSetter setRow) => Card(
                    child: ListTile(
                      leading: widget.makeMode
                          ? passageSelectCheckbox(
                              classNo: widget.classNo,
                              subject: widget.subject,
                              passage: unseen[i],
                              onChanged: () => setRow(() {}),
                            )
                          : Icon(Icons.article_outlined, color: kPrimary),
                      subtitle: widget.makeMode
                          ? Text(tr(
                              'Passage select করলে প্রশ্নপত্রে যাবে · ${numStr(passageSelectedCount(unseen[i], widget.classNo, Store.instance.selectedIds))}/${numStr(passageEffectiveTotal(unseen[i], widget.classNo))}টি প্রশ্ন select করা',
                              'Select the passage to include it in the paper · ${passageSelectedCount(unseen[i], widget.classNo, Store.instance.selectedIds)}/${passageEffectiveTotal(unseen[i], widget.classNo)} questions selected'))
                          : null,
                      title: Text(() {
                        final String title =
                            _pStr(unseen[i], <String>['title', 'name']);
                        final String cleaned = cleanPassageHead(title);
                        if (cleaned.isNotEmpty) return cleaned;
                        final String text = _pStr(
                            unseen[i], <String>['passage', 'text', 'content']);
                        final String first = text.split('\n').first.trim();
                        if (first.isEmpty) {
                          return tr(
                              'Passage ${numStr(i + 1)}', 'Passage ${i + 1}');
                        }
                        return first.length > 70
                            ? '${first.substring(0, 70)}…'
                            : first;
                      }(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: kInk, fontWeight: FontWeight.w800)),
                      trailing: Icon(Icons.chevron_right, color: kMuted),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PassageReadingScreen(
                              classNo: widget.classNo,
                              subject: widget.subject,
                              passage: unseen[i],
                              makeMode: widget.makeMode,
                              targetSetId: widget.targetSetId,
                            ),
                          ),
                        );
                        setRow(() {});
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// দ্বিতীয় ধাপ: ওই chapter-এর lesson তালিকা — শুধু passage
/// আছে এমন lesson। Lesson-এ চাপলেই passage খুলবে।
class PassageLessonScreen extends StatelessWidget {
  const PassageLessonScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.chapter,
    required this.passages,
    required this.makeMode,
    this.targetSetId,
  });
  final int classNo;
  final String subject;
  final String chapter;
  final List<Map<dynamic, dynamic>> passages;
  final bool makeMode;
  final String? targetSetId;

  @override
  Widget build(BuildContext context) {
    // Lesson স্বাভাবিক ক্রমে (Lesson 1, 2, …, 10), সমান
    // হলে pack-এর ক্রমই থাকে।
    final List<Map<dynamic, dynamic>> rawList =
        passages.where(_hasPassageText).toList();
    final List<int> lessonOrder =
        List<int>.generate(rawList.length, (int i) => i);
    lessonOrder.sort((int x, int y) {
      final int c = compareChapterNames(
          _passageLesson(rawList[x]), _passageLesson(rawList[y]));
      return c != 0 ? c : x.compareTo(y);
    });
    final List<Map<dynamic, dynamic>> list = <Map<dynamic, dynamic>>[
      for (final int i in lessonOrder) rawList[i]
    ];
    return Scaffold(
      backgroundColor: kBg,
      bottomNavigationBar: makeMode
          ? selectionCreateBar(context,
              classNo: classNo, subject: subject, targetSetId: targetSetId)
          : null,
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(chapter, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[themeModeTopButton(), fontSizeTopButton()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter setList) =>
                ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              itemCount: list.length,
              itemBuilder: (BuildContext context, int i) {
                final Map<dynamic, dynamic> p = list[i];
                final String lesson = _passageLesson(p);
                final String title = _pStr(p, <String>['title', 'name']);
                final String head = cleanPassageHead(<String>[
                  if (lesson.isNotEmpty) lesson,
                  if (title.isNotEmpty && title != lesson) title,
                ].join(' · '));
                return RepaintBoundary(
                  child: StatefulBuilder(
                    builder: (BuildContext context, StateSetter setRow) => Card(
                      child: ListTile(
                        leading: makeMode
                            ? passageSelectCheckbox(
                                classNo: classNo,
                                subject: subject,
                                passage: p,
                                onChanged: () => setRow(() {}),
                              )
                            : Icon(Icons.article_outlined, color: kPrimary),
                        subtitle: makeMode
                            ? Text(tr(
                                'Passage select করলে প্রশ্নপত্রে যাবে · ${numStr(passageSelectedCount(p, classNo, Store.instance.selectedIds))}/${numStr(passageEffectiveTotal(p, classNo))}টি প্রশ্ন select করা',
                                'Select the passage to include it in the paper · ${passageSelectedCount(p, classNo, Store.instance.selectedIds)}/${passageEffectiveTotal(p, classNo)} questions selected'))
                            : null,
                        title: Text(
                            head.isEmpty
                                ? tr('Passage ${numStr(i + 1)}',
                                    'Passage ${i + 1}')
                                : head,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        trailing: Icon(Icons.chevron_right, color: kMuted),
                        // ভেতরে select করে ফিরলে lesson count
                        // নতুন selected সংখ্যাই দেখাবে, ০ নয়।
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PassageReadingScreen(
                                classNo: classNo,
                                subject: subject,
                                passage: p,
                                makeMode: makeMode,
                                targetSetId: targetSetId,
                              ),
                            ),
                          );
                          setRow(() {});
                        },
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

String _stablePassageId(int classNo, String text, int index) {
  int h = 2166136261;
  for (final int c in text.codeUnits) {
    h = ((h ^ c) * 16777619) & 0xffffffff;
  }
  return 'passage-$classNo-${h.toRadixString(16)}-$index';
}

/// Make mode-এ passage select (akter, 2026-12-26): Class
/// 6–Intermediate English 1st-এ passage তালিকা থেকেই পুরো
/// passage-এর সব প্রশ্ন এক tap-এ select/deselect, আবার
/// passage খুলে একটা একটা করেও select করা যাবে।
List<Map<dynamic, dynamic>> passageQuestionsOf(Map<dynamic, dynamic> passage) {
  final dynamic raw = passage['questions'];
  if (raw is! List) return const <Map<dynamic, dynamic>>[];
  return raw.whereType<Map<dynamic, dynamic>>().toList();
}

String passageQuestionIdFor(
    Map<dynamic, dynamic> q, int classNo, String passageText, int index) {
  final String id = _pStr(q, <String>['id']);
  return id.isEmpty ? _stablePassageId(classNo, passageText, index) : id;
}

/// Information Transfer row কিনা (akter, build 173):
/// পুরো টেবিল একটাই select item, প্রতি শূন্যস্থান নয়।
bool isInformationTransferRow(
    int classNo, Map<dynamic, dynamic> passage, Map<dynamic, dynamic> q) {
  // Poem lesson (akter 2026-12-28 screenshot): poem flag
  // ছাড়া Q8 section Seen slot-এ null হয়ে chapter lesson
  // নামে যেত — paper-এ sequential নম্বর + poem text ছাপা।
  // Manual/standard দুই select-ই এই এক conversion দিয়ে যায়।
  final String? slot = passageQuestionSlot(
      classNo, _passageIsUnseen(passage), q,
      poem: passageIsPoem(passage));
  return slot != null && slot.contains('Information Transfer');
}

List<Map<dynamic, dynamic>> informationTransferRows(
        int classNo, Map<dynamic, dynamic> passage) =>
    <Map<dynamic, dynamic>>[
      for (final Map<dynamic, dynamic> q in passageQuestionsOf(passage))
        if (isInformationTransferRow(classNo, passage, q)) q,
    ];

String informationTransferWholeId(Map<dynamic, dynamic> passage, int classNo) =>
    '${passageBlockIdFor(passage, classNo)}-information-transfer';

/// একটা Information Transfer টেবিল = একটা whole question
/// (audit 2026-12-26): নতুন pack-এ প্রতি `type: table`
/// item-ই আলাদা টেবিল (এক passage-এ ২+ টেবিল থাকলে সব
/// row এক বিশাল টেবিলে জোড়া নয়)। পুরোনো pack-এর short
/// row-গুলো sourceLabel ধরে group — একই label-এর row
/// এক টেবিল, ভিন্ন label আলাদা টেবিল (saved set ভাঙে না:
/// প্রথম group-এর whole id আগের synthetic id-ই)।
class InformationTransferGroup {
  const InformationTransferGroup({
    required this.items,
    required this.indexes,
    required this.wholeId,
    required this.isTableItem,
    required this.sourceLabel,
  });
  final List<Map<dynamic, dynamic>> items;
  final List<int> indexes;
  final String wholeId;
  final bool isTableItem;
  final String sourceLabel;
}

bool _isWholeTableItem(Map<dynamic, dynamic> q) {
  if (_pStr(q, <String>['type']).toLowerCase() == 'table') return true;
  // type short হলেও stem-এ আসল pipe টেবিল থাকলে সেটাই
  // পুরো টেবিল (আগের কিছু pack-এর রূপ)।
  return parsePipeTable(_pStr(q, <String>['stem', 'question'])) != null;
}

List<InformationTransferGroup> informationTransferGroups(
    int classNo, Map<dynamic, dynamic> passage) {
  final String text = _pStr(passage, <String>['passage', 'text', 'content']);
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  final List<InformationTransferGroup> out = <InformationTransferGroup>[];
  final Map<String, int> legacyAt = <String, int>{};
  String wholeIdFor(Map<dynamic, dynamic> q, int index) {
    // প্রথম টেবিল আগের synthetic whole id-ই রাখে, যাতে
    // আগের saved set/selection count না ভাঙে; পরের
    // টেবিলগুলো নিজের item id-তে আলাদা select হয়।
    if (out.isEmpty) return informationTransferWholeId(passage, classNo);
    return passageQuestionIdFor(q, classNo, text, index);
  }

  for (int i = 0; i < qs.length; i++) {
    final Map<dynamic, dynamic> q = qs[i];
    if (!isInformationTransferRow(classNo, passage, q)) continue;
    final String label = _pStr(q, <String>['sourceLabel', 'source_label']);
    if (_isWholeTableItem(q)) {
      out.add(InformationTransferGroup(
        items: <Map<dynamic, dynamic>>[q],
        indexes: <int>[i],
        wholeId: wholeIdFor(q, i),
        isTableItem: true,
        sourceLabel: label,
      ));
      continue;
    }
    final int? at = legacyAt[label];
    if (at == null) {
      legacyAt[label] = out.length;
      out.add(InformationTransferGroup(
        items: <Map<dynamic, dynamic>>[q],
        indexes: <int>[i],
        wholeId: wholeIdFor(q, i),
        isTableItem: false,
        sourceLabel: label,
      ));
    } else {
      final InformationTransferGroup g = out[at];
      out[at] = InformationTransferGroup(
        items: <Map<dynamic, dynamic>>[...g.items, q],
        indexes: <int>[...g.indexes, i],
        wholeId: g.wholeId,
        isTableItem: false,
        sourceLabel: g.sourceLabel,
      );
    }
  }
  // একই whole id দুই group-এ হলে (item id না থাকলে stable
  // id মিলে যাওয়া) পরেরটায় suffix — select আলাদা থাকবে।
  final Set<String> seen = <String>{};
  for (int i = 0; i < out.length; i++) {
    final InformationTransferGroup g = out[i];
    if (seen.add(g.wholeId)) continue;
    String id = '${g.wholeId}-${i + 1}';
    while (!seen.add(id)) {
      id = '$id-x';
    }
    out[i] = InformationTransferGroup(
      items: g.items,
      indexes: g.indexes,
      wholeId: id,
      isTableItem: g.isTableItem,
      sourceLabel: g.sourceLabel,
    );
  }
  return out;
}

/// Effective item সংখ্যা: প্রতি Information Transfer টেবিল
/// ১টা item (legacy row group-ও ১টা)। তালিকার count খোলা
/// content-এর সঙ্গে মিলবে (akter, 2026-12-27-au): pattern-
/// বাইরের প্রশ্ন (Seen-এর ভেতরে leaked Q8/Q9) খুললে দেখা
/// যায় না, তাই count-এও নয় — আগে তালিকায় বেশি দেখাত।
int passageEffectiveTotal(Map<dynamic, dynamic> passage, int classNo) {
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  final List<InformationTransferGroup> groups =
      informationTransferGroups(classNo, passage);
  final Set<int> infoIndexes = <int>{
    for (final InformationTransferGroup g in groups) ...g.indexes,
  };
  final bool unseen = _passageIsUnseen(passage);
  final bool poem = passageIsPoem(passage);
  final bool hasPattern =
      passagePatternSlots(classNo, unseen, poem: poem).isNotEmpty;
  int n = groups.length;
  for (int i = 0; i < qs.length; i++) {
    if (infoIndexes.contains(i)) continue;
    if (hasPattern &&
        passageQuestionSlot(classNo, unseen, qs[i], poem: poem) == null) {
      continue;
    }
    n++;
  }
  return n;
}

int passageSelectedCount(
    Map<dynamic, dynamic> passage, int classNo, Set<String> selectedIds) {
  final String text = _pStr(passage, <String>['passage', 'text', 'content']);
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  final List<InformationTransferGroup> groups =
      informationTransferGroups(classNo, passage);
  final Set<int> infoIndexes = <int>{
    for (final InformationTransferGroup g in groups) ...g.indexes,
  };
  final bool unseen = _passageIsUnseen(passage);
  final bool poem = passageIsPoem(passage);
  final bool hasPattern =
      passagePatternSlots(classNo, unseen, poem: poem).isNotEmpty;
  int n = 0;
  for (int i = 0; i < qs.length; i++) {
    if (infoIndexes.contains(i)) continue;
    // Effective total-এর মতোই শুধু খুললে-দেখা প্রশ্ন গুনবে,
    // নইলে selected/total মিলত না।
    if (hasPattern &&
        passageQuestionSlot(classNo, unseen, qs[i], poem: poem) == null) {
      continue;
    }
    if (selectedIds.contains(passageQuestionIdFor(qs[i], classNo, text, i))) {
      n++;
    }
  }
  for (final InformationTransferGroup g in groups) {
    if (selectedIds.contains(g.wholeId)) n++;
  }
  return n;
}

/// একটা Information Transfer টেবিল এক Question হিসেবে:
/// table item-এর stem হুবহু (pipe column অক্ষত, `|` বদলে
/// `/` নয়), legacy row group আগের No./Information রূপে।
/// Practice/Make/Sample/paper/PDF একই stem দেখে।
Question informationTransferGroupQuestion(
  Map<dynamic, dynamic> passage,
  int classNo,
  String subject,
  InformationTransferGroup group,
) {
  final Map<dynamic, dynamic> first = group.items.first;
  final String slotLabel =
      passageQuestionSlot(classNo, _passageIsUnseen(passage), first) ??
          'Q4 · Information Transfer';
  String boardOf(Map<dynamic, dynamic> q) => _pStr(q, <String>['board']).isEmpty
      ? _pStr(passage, <String>['board'])
      : _pStr(q, <String>['board']);
  String yearOf(Map<dynamic, dynamic> q) => _pStr(q, <String>['year']).isEmpty
      ? _pStr(passage, <String>['year'])
      : _pStr(q, <String>['year']);
  if (group.isTableItem) {
    return Question(
      id: group.wholeId,
      classNo: classNo,
      division: '',
      subject: subject,
      chapter: slotLabel,
      source: _pStr(first, <String>['source']).isEmpty
          ? 'textbook'
          : _pStr(first, <String>['source']),
      type: 'table',
      stem: _pStr(first, <String>['stem', 'question']),
      options: const <String>[],
      board: boardOf(first),
      year: yearOf(first),
      institution: _pStr(first, <String>['institution', 'school', 'college']),
      answer: _pStr(first, <String>['answer']),
      explanation: _pStr(first, <String>['explanation']),
      sourceLabel: group.sourceLabel,
      passageId: passageBlockIdFor(passage, classNo),
    );
  }
  const List<String> roman = <String>[
    '(i)',
    '(ii)',
    '(iii)',
    '(iv)',
    '(v)',
    '(vi)',
    '(vii)',
    '(viii)'
  ];
  String cleanRow(String stem) => stem
      .replaceFirst(RegExp(r'^\s*\((?:i{1,3}|iv|v|vi{1,3})\)\s*[—–-]?\s*'), '')
      // ভেতরের '(ii) —' blank চিহ্নটা '____' হবে, নম্বর নয়।
      .replaceAll(RegExp(r'\((?:i{1,3}|iv|v|vi{1,3})\)\s*[—–-]'), '____')
      .trim();
  final StringBuffer stem = StringBuffer('| No. | Information |\n|---|---|');
  final List<String> answers = <String>[];
  for (int i = 0; i < group.items.length; i++) {
    final String label = i < roman.length ? roman[i] : '(${i + 1})';
    // Legacy row এক cell-এ বসে — ভেতরের '|' থাকলে cell
    // ভেঙে যেত, তাই শুধু এই রূপেই '/'।
    final String body =
        cleanRow(_pStr(group.items[i], <String>['stem', 'question']))
            .replaceAll('|', '/');
    stem.write('\n| $label | $body |');
    final String ans = _pStr(group.items[i], <String>['answer']);
    if (ans.isNotEmpty) answers.add('$label $ans');
  }
  return Question(
    id: group.wholeId,
    classNo: classNo,
    division: '',
    subject: subject,
    chapter: slotLabel,
    source: 'textbook',
    type: 'short',
    stem: stem.toString(),
    options: const <String>[],
    board: boardOf(first),
    year: yearOf(first),
    answer: answers.join('\n'),
    sourceLabel: group.sourceLabel,
    passageId: passageBlockIdFor(passage, classNo),
  );
}

/// প্রথম টেবিলটা (Standard paper-এর Q4/Q5 একটাই টেবিল)।
Question informationTransferWholeQuestion(
    Map<dynamic, dynamic> passage, int classNo, String subject) {
  final List<InformationTransferGroup> groups =
      informationTransferGroups(classNo, passage);
  return informationTransferGroupQuestion(
      passage, classNo, subject, groups.first);
}

List<Question> informationTransferWholeQuestions(
        Map<dynamic, dynamic> passage, int classNo, String subject) =>
    <Question>[
      for (final InformationTransferGroup g
          in informationTransferGroups(classNo, passage))
        informationTransferGroupQuestion(passage, classNo, subject, g),
    ];

void toggleInformationTransferGroup({
  required int classNo,
  required String subject,
  required Map<dynamic, dynamic> passage,
  required InformationTransferGroup group,
}) {
  final String id = group.wholeId;
  final bool was = Store.instance.selectedIds.contains(id);
  if (!was) {
    Store.instance.addQuestionsBatch(<Question>[
      informationTransferGroupQuestion(passage, classNo, subject, group)
    ]);
  }
  Store.instance.setSelectedBatch(<String>[id],
      selected: !was, classNo: classNo, subject: subject);
  if (was &&
      Store.instance.isLocalQuestion(id) &&
      !Store.instance.sets
          .any((QuestionSet set) => set.questionIds.contains(id))) {
    Store.instance.deleteQuestionsBatch(<String>[id]);
  }
}

void toggleInformationTransferWhole({
  required int classNo,
  required String subject,
  required Map<dynamic, dynamic> passage,
}) {
  final List<InformationTransferGroup> groups =
      informationTransferGroups(classNo, passage);
  if (groups.isEmpty) return;
  toggleInformationTransferGroup(
      classNo: classNo,
      subject: subject,
      passage: passage,
      group: groups.first);
}

/// Passage block-এর id: passage নিজে আলাদা select item।
/// নিয়ম (akter, 2026-12-26): passage select করলেই কেবল
/// passage প্রশ্নপত্রে যাবে; শুধু প্রশ্ন select করলে passage
/// যাবে না। আগে প্রতি MCQ-র stem-এ পুরো passage থাকত —
/// প্রতি প্রশ্নের সঙ্গে একটা করে passage চলে যেত আর select
/// স্লো হতো।
String passageBlockIdFor(Map<dynamic, dynamic> passage, int classNo) {
  final String text = _pStr(passage, <String>['passage', 'text', 'content']);
  return 'passage-block-${_stablePassageId(classNo, text, 0)}';
}

bool isPassageSelected(Map<dynamic, dynamic> passage, int classNo) =>
    Store.instance.selectedIds.contains(passageBlockIdFor(passage, classNo));

Question _passageBlockQuestion(
    Map<dynamic, dynamic> passage, int classNo, String subject) {
  final String text = _pStr(passage, <String>['passage', 'text', 'content']);
  final String id = passageBlockIdFor(passage, classNo);
  return Question(
    id: id,
    classNo: classNo,
    division: '',
    subject: subject,
    chapter: <String>[_passageChapter(passage), _passageLesson(passage)]
        .where((String e) => e.isNotEmpty)
        .join(': '),
    source: 'textbook',
    type: 'passage',
    stem: text,
    options: const <String>[],
    board: _pStr(passage, <String>['board']),
    year: _pStr(passage, <String>['year']),
    passageId: id,
  );
}

Question _passageQuestion(
    Map<dynamic, dynamic> q,
    Map<dynamic, dynamic> passage,
    int classNo,
    String subject,
    String passageText,
    int index) {
  final dynamic rawOptions = q['options'];
  final List<String> options = rawOptions is List
      ? rawOptions.map((dynamic e) => e.toString()).toList()
      : <String>[];
  final String? slot = passageQuestionSlot(
      classNo, _passageIsUnseen(passage), q,
      poem: passageIsPoem(passage));
  // Q5 Summary-তে board/year প্রশ্নে না থাকলে passage-এরটাই
  // (akter, 2026-12-27-av): নইলে paper-এ board tag হারাত।
  // বাকি slot-এ আগের মতোই শুধু প্রশ্নের নিজের board।
  final bool isSummary = slot?.contains('Summary') ?? false;
  String boardOrPassage(String key) {
    final String own = _pStr(q, <String>[key]);
    return own.isNotEmpty || !isSummary ? own : _pStr(passage, <String>[key]);
  }

  return Question(
    id: passageQuestionIdFor(q, classNo, passageText, index),
    classNo: classNo,
    division: '',
    subject: subject,
    // Chapter-এ pattern slot (Q1 · MCQ…): paper/marks root
    // থেকে automatic, lesson নামে sequential নম্বর নয়।
    chapter: slot ??
        <String>[_passageChapter(passage), _passageLesson(passage)]
            .where((String e) => e.isNotEmpty)
            .join(': '),
    source: _pStr(q, <String>['source']).isEmpty
        ? 'textbook'
        : _pStr(q, <String>['source']),
    type: _pStr(q, <String>['type']).isEmpty
        ? (options.isNotEmpty ? 'mcq' : 'short')
        : _pStr(q, <String>['type']),
    // Stem-এ শুধু প্রশ্নটাই — passage আলাদা select item।
    stem: _pStr(q, <String>['stem', 'question']),
    options: options,
    board: boardOrPassage('board'),
    year: boardOrPassage('year'),
    institution: _pStr(q, <String>['institution', 'school', 'college']),
    answer: _pStr(q, <String>['answer']),
    explanation: _pStr(q, <String>['explanation']),
    sourceLabel: _pStr(q, <String>['sourceLabel', 'source_label']),
    passageId: passageBlockIdFor(passage, classNo),
  );
}

/// Passage প্রশ্নপত্রে যাবে কিনা — শুধু এই toggle-এই ঠিক হয়।
void togglePassageInclusion({
  required int classNo,
  required String subject,
  required Map<dynamic, dynamic> passage,
}) {
  final String id = passageBlockIdFor(passage, classNo);
  if (Store.instance.selectedIds.contains(id)) {
    Store.instance.setSelectedBatch(<String>[id],
        selected: false, classNo: classNo, subject: subject);
    if (Store.instance.isLocalQuestion(id) &&
        !Store.instance.sets
            .any((QuestionSet set) => set.questionIds.contains(id))) {
      Store.instance.deleteQuestionsBatch(<String>[id]);
    }
    return;
  }
  Store.instance.addQuestionsBatch(
      <Question>[_passageBlockQuestion(passage, classNo, subject)]);
  Store.instance.setSelectedBatch(<String>[id],
      selected: true, classNo: classNo, subject: subject);
  // প্রশ্ন আগে select করা থাকলেও passage তাদের আগেই বসবে।
  final String text = _pStr(passage, <String>['passage', 'text', 'content']);
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  Store.instance.moveSelectedBefore(id, <String>[
    for (int i = 0; i < qs.length; i++)
      passageQuestionIdFor(qs[i], classNo, text, i),
  ]);
}

/// পুরো passage-এর সব প্রশ্ন select/deselect এক batch-এ:
/// প্রতি প্রশ্নে notify/save/rebuild নয়, শেষে একবারই —
/// Unseen select স্লো হওয়ার fix। Passage inclusion এতে
/// বদলায় না: সব প্রশ্ন select করলেও passage যাবে না,
/// passage আলাদা করে select করতে হবে।
/// Standard select-এর পরিকল্পনা (pure, testable): কোন
/// index-গুলো select হবে, pattern slot order-এ সাজানো —
/// Seen: Q1 MCQ 7 + Q2 Answering 5 + Q3 Gap 1 = 13;
/// Unseen: Q4 Information Transfer (whole) + Q5 Summary 1।
/// Pattern-বাইরের item (slot null, যেমন Seen passage-এর
/// ভেতরে থাকা Q8/Q9) Standard select-এ আসবে না — আগে
/// slot '' bucket-এ সব ঢুকে যেত, আবার Q3 বাদ পড়লে
/// 12 হয়ে যেত। ফেরত: (সাজানো index, info whole নেবে কিনা)।
@visibleForTesting
(List<int>, bool) standardPassageSelectPlan(
    int classNo, Map<dynamic, dynamic> passage) {
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  final bool unseen = _passageIsUnseen(passage);
  final List<String> order =
      passagePatternSlots(classNo, unseen, poem: passageIsPoem(passage));
  final Map<String, int> perSlot = <String, int>{};
  final List<(int, int)> picked = <(int, int)>[]; // (slot order, index)
  for (int i = 0; i < qs.length; i++) {
    if (isInformationTransferRow(classNo, passage, qs[i])) continue;
    final String? slot = passageQuestionSlot(classNo, unseen, qs[i],
        poem: passageIsPoem(passage));
    if (slot == null || slot.isEmpty) continue;
    // SSC Unseen Standard select = Q4 Information Transfer +
    // Q5 Summary শুধু (akter, 2026-12-27-av): Q3 Gap এই
    // passage-এ দেখা/select করা যাবে, কিন্তু Standard-এ নয়।
    if (normalizeClassNo(classNo) == 9 && unseen && slot.contains('Gap')) {
      continue;
    }
    // HSC Seen Standard = Q1A MCQ 5 + Q1B Answering 5 শুধু
    // (2026-12-28-bv): Q2 Flow/Q3 Summary আলাদা slot-এ
    // একবার, Seen select-এ duplicate নয়।
    if (normalizeClassNo(classNo) == 11 &&
        (slot.contains('Flow Chart') || slot.contains('Summary'))) {
      continue;
    }
    int limit = 999;
    if (slot.contains('MCQ')) {
      limit = normalizeClassNo(classNo) == 11 ? 5 : 7;
    } else if (slot.contains('Answering')) {
      limit = 5;
    } else if (slot.contains('Summary') || slot.contains('Flow Chart')) {
      limit = 1;
    } else if (slot.contains('Gap')) {
      // SSC Q3 whole gap passage একটাই item (5 gap ভেতরে)।
      limit = 1;
    } else if (slot.contains('Vocabulary') || slot.contains('True/False')) {
      limit = 5;
    } else if (slot.contains('Poem') && !slot.contains('Theme')) {
      // Q8 Poems Standard select-ও a–h 8টা (any five)।
      limit = 8;
    } else if (slot.contains('Poem')) {
      limit = 7;
    }
    final int n = perSlot[slot] ?? 0;
    if (n < limit) {
      final int at = order.indexOf(slot);
      picked.add((at < 0 ? order.length : at, i));
      perSlot[slot] = n + 1;
    }
  }
  picked.sort(((int, int) a, (int, int) b) =>
      a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  final bool info = informationTransferGroups(classNo, passage).isNotEmpty;
  return (<int>[for (final (int, int) e in picked) e.$2], info);
}

/// SSC Seen Q1–Q3 warning (akter, 2026-12-27-au): Standard
/// select ১৩টির (Q1 MCQ ৭ + Q2 Answering ৫ + Q3 Gap ১) কম
/// হলে, বা কোনো section missing/কম থাকলে, passage খুললেই
/// চোখে পড়ার মতো Bengali warning — নীরবে কম select নয়।
/// ঠিক ১৩টি হলে null (warning নয়)। SSC Seen ছাড়া নয়:
/// Unseen/Poem/অন্য class-এ এই হিসাব খাটে না।
@visibleForTesting
String? seenStandardSelectWarning(int classNo, Map<dynamic, dynamic> passage) {
  if (normalizeClassNo(classNo) != 9) return null;
  if (_passageIsUnseen(passage) || passageIsPoem(passage)) return null;
  final (List<int> idx, bool _) = standardPassageSelectPlan(classNo, passage);
  if (idx.length >= 13) return null;
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  final Map<String, int> have = <String, int>{};
  for (final int i in idx) {
    final String? slot = passageQuestionSlot(classNo, false, qs[i]);
    if (slot == null) continue;
    final String q = slot.split(' ·').first;
    have[q] = (have[q] ?? 0) + 1;
  }
  const Map<String, int> need = <String, int>{'Q1': 7, 'Q2': 5, 'Q3': 1};
  final List<String> missing = <String>[
    for (final MapEntry<String, int> e in need.entries)
      if ((have[e.key] ?? 0) < e.value)
        '${e.key} (${numStr(have[e.key] ?? 0)}/${numStr(e.value)})',
  ];
  return tr(
      'সতর্কতা: Standard select ১৩টির কম: ${numStr(idx.length)}টি'
          '${missing.isEmpty ? '' : ' — ${missing.join(', ')} missing থাকতে পারে'}',
      'Warning: Standard select is under 13: ${idx.length}'
          '${missing.isEmpty ? '' : ' — ${missing.join(', ')} may be missing'}');
}

void togglePassageAllQuestions({
  required int classNo,
  required String subject,
  required Map<dynamic, dynamic> passage,
}) {
  final String text = _pStr(passage, <String>['passage', 'text', 'content']);
  final List<Map<dynamic, dynamic>> qs = passageQuestionsOf(passage);
  if (qs.isEmpty) return;
  // Standard select (akter 2026-12-27): Select all নয় —
  // Seen: MCQ 7 (HSC 5) + Answering 5 + Q3 Gap 1 = 13;
  // Unseen: 1 Information Transfer + 1 Summary।
  // Selection order = pattern order, যাতে paper-এ Q3
  // তৃতীয় group-এই বসে (serial selection order-এই)।
  final (List<int> keepIdx, bool takeInfo) =
      standardPassageSelectPlan(classNo, passage);
  final List<InformationTransferGroup> infoGroups =
      takeInfo ? informationTransferGroups(classNo, passage) : const [];
  // Information Transfer whole item তার slot-এর জায়গায়:
  // Unseen-এ Summary-র আগে (আগে শেষে যোগ হতো বলে
  // paper-এ Summary আগে চলে আসত)।
  final List<String> ids = <String>[];
  final List<Question> questions = <Question>[];
  void addInfo() {
    ids.add(infoGroups.first.wholeId);
    questions.add(informationTransferGroupQuestion(
        passage, classNo, subject, infoGroups.first));
  }

  bool infoAdded = false;
  for (final int i in keepIdx) {
    final String? slot = passageQuestionSlot(
        classNo, _passageIsUnseen(passage), qs[i],
        poem: passageIsPoem(passage));
    if (!infoAdded &&
        infoGroups.isNotEmpty &&
        slot != null &&
        (slot.contains('Summary') || slot.contains('Flow Chart'))) {
      addInfo();
      infoAdded = true;
    }
    ids.add(passageQuestionIdFor(qs[i], classNo, text, i));
    questions.add(_passageQuestion(qs[i], passage, classNo, subject, text, i));
  }
  if (!infoAdded && infoGroups.isNotEmpty) addInfo();
  final bool allSelected =
      ids.isNotEmpty && ids.every(Store.instance.selectedIds.contains);
  if (!allSelected) {
    Store.instance.addQuestionsBatch(questions);
    Store.instance.setSelectedBatch(ids,
        selected: true, classNo: classNo, subject: subject);
  } else {
    Store.instance.setSelectedBatch(ids,
        selected: false, classNo: classNo, subject: subject);
    final List<String> gone = ids
        .where((String id) =>
            Store.instance.isLocalQuestion(id) &&
            !Store.instance.sets
                .any((QuestionSet set) => set.questionIds.contains(id)))
        .toList();
    Store.instance.deleteQuestionsBatch(gone);
  }
}

/// Passage row-এর checkbox (শুধু Make mode): passage নিজে
/// select — প্রশ্নপত্রে passage যাবে কিনা সেটাই ঠিক করে।
Widget passageSelectCheckbox({
  required int classNo,
  required String subject,
  required Map<dynamic, dynamic> passage,
  required VoidCallback onChanged,
}) {
  return Tooltip(
    message: tr('Passage select করলে প্রশ্নপত্রে যাবে',
        'Select the passage to include it in the paper'),
    child: Checkbox(
      value: isPassageSelected(passage, classNo),
      activeColor: kAmber,
      onChanged: (_) {
        togglePassageInclusion(
            classNo: classNo, subject: subject, passage: passage);
        onChanged();
      },
    ),
  );
}

/// সব প্রশ্ন একসঙ্গে select-এর checkbox (passage-এর ভেতরে)।
Widget passageAllQuestionsCheckbox({
  required int classNo,
  required String subject,
  required Map<dynamic, dynamic> passage,
  required VoidCallback onChanged,
}) {
  final int total = passageEffectiveTotal(passage, classNo);
  final int picked =
      passageSelectedCount(passage, classNo, Store.instance.selectedIds);
  return Checkbox(
    value: total > 0 && picked == total,
    tristate: true,
    activeColor: kAmber,
    onChanged: total == 0
        ? null
        : (_) {
            togglePassageAllQuestions(
                classNo: classNo, subject: subject, passage: passage);
            onChanged();
          },
  );
}

/// শব্দার্থ table (akter, ২০২৬-১২-২৬, সব class): শুধু
/// একটা table, মোট ২ column — শব্দ | অর্থ। আগের দুটো
/// পাশাপাশি table (মোট ৪ column) বাদ।
Widget wordMeaningTables(
  List<(String, String)> words, {
  required Color ink,
  required Color border,
  required Color headerBg,
  double fontSize = 15,
}) {
  Widget oneTable(List<(String, String)> part) {
    Widget cell(String text, {bool header = false, bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: Text(text,
              style: TextStyle(
                  color: ink,
                  fontSize: header ? fontSize - 1 : fontSize,
                  fontWeight:
                      header || bold ? FontWeight.w800 : FontWeight.w500,
                  height: 1.35)),
        );
    return Table(
      border: TableBorder.all(color: border, width: 1),
      columnWidths: const <int, TableColumnWidth>{
        0: FlexColumnWidth(1),
        1: FlexColumnWidth(1.15),
      },
      children: <TableRow>[
        TableRow(
          decoration: BoxDecoration(color: headerBg),
          children: <Widget>[
            cell(tr('শব্দ', 'Word'), header: true),
            cell(tr('অর্থ', 'Meaning'), header: true),
          ],
        ),
        for (final (String w, String m) in part)
          TableRow(children: <Widget>[cell(w, bold: true), cell(m)]),
      ],
    );
  }

  return oneTable(words);
}

class PassageReadingScreen extends StatefulWidget {
  const PassageReadingScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.passage,
    required this.makeMode,
    this.targetSetId,
  });
  final int classNo;
  final String subject;
  final Map<dynamic, dynamic> passage;
  final bool makeMode;
  final String? targetSetId;
  @override
  State<PassageReadingScreen> createState() => _PassageReadingScreenState();
}

class _PassageReadingScreenState extends State<PassageReadingScreen> {
  final Map<int, int> _picked = <int, int>{};
  bool _showPassage = true; // passage default দেখা যাবে
  bool _showMeaning = false; // বাংলা অর্থ default লুকানো
  bool _showWords = false; // default বন্ধ: বড় table scroll আটকাত, tap-এ খোলে
  // Q1/Q2-এর Extra প্রশ্ন ভাঁজ করা; tap-এ খোলে (akter)।
  final Set<String> _expandedPassageGroups = <String>{};

  List<(String, String)>? _wordsCache;
  List<Map<dynamic, dynamic>>? _questionsCache;

  List<(String, String)> get _words {
    final List<(String, String)>? hit = _wordsCache;
    if (hit != null) return hit;
    final dynamic raw = widget.passage['wordMeanings'] ??
        widget.passage['word_meanings'] ??
        widget.passage['words'] ??
        widget.passage['vocabulary'];
    final List<(String, String)> out = <(String, String)>[];
    if (raw is List) {
      for (final dynamic e in raw) {
        if (e is Map) {
          final String w = (e['word'] ?? e['term'] ?? '').toString().trim();
          final String m =
              (e['meaning'] ?? e['bangla'] ?? '').toString().trim();
          if (w.isNotEmpty && m.isNotEmpty) out.add((w, m));
        }
      }
    } else if (raw is Map) {
      raw.forEach((dynamic k, dynamic v) {
        if (k.toString().trim().isNotEmpty && v.toString().trim().isNotEmpty) {
          out.add((k.toString().trim(), v.toString().trim()));
        }
      });
    }
    return _wordsCache = out;
  }

  List<Map<dynamic, dynamic>> get _questions {
    final List<Map<dynamic, dynamic>>? hit = _questionsCache;
    if (hit != null) return hit;
    final dynamic raw = widget.passage['questions'];
    if (raw is! List) {
      return _questionsCache = const <Map<dynamic, dynamic>>[];
    }
    return _questionsCache = raw.whereType<Map<dynamic, dynamic>>().toList();
  }

  Future<void> _toggleSelect(
      Map<dynamic, dynamic> q, int index, String passageText,
      {bool refreshScreen = true}) async {
    final String id =
        passageQuestionIdFor(q, widget.classNo, passageText, index);
    final bool wasSelected = Store.instance.selectedIds.contains(id);
    if (!wasSelected) {
      // Batch upsert: পুরনো local কপিতে stem-এ passage থাকলেও
      // নতুন stem শুধু প্রশ্নটাই — passage আলাদা select ছাড়া
      // প্রশ্নপত্রে যাবে না। Notify/save একবারই, tap instant।
      Store.instance.addQuestionsBatch(<Question>[
        _passageQuestion(q, widget.passage, widget.classNo, widget.subject,
            passageText, index),
      ]);
    }
    Store.instance.setSelectedBatch(<String>[id],
        selected: !wasSelected,
        classNo: widget.classNo,
        subject: widget.subject);
    if (wasSelected &&
        Store.instance.isLocalQuestion(id) &&
        !Store.instance.sets
            .any((QuestionSet set) => set.questionIds.contains(id))) {
      Store.instance.deleteQuestionsBatch(<String>[id]);
    }
    if (refreshScreen && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final Map<dynamic, dynamic> p = widget.passage;
    final String chapter = _passageChapter(p);
    final String lesson = _passageLesson(p);
    final String title = _pStr(p, <String>['title', 'name']);
    final String head = cleanPassageHead(<String>[
      if (chapter.isNotEmpty) chapter,
      if (lesson.isNotEmpty) lesson,
      if (title.isNotEmpty && title != lesson) title,
    ].join(' · '));
    // ওপরে শুধু board ছোট নাম + সাল (DB 2024, CTGB 2024);
    // board-এ না এলে label-ই নয় (akter 2026-12-26)।
    final List<String> labels = passageBoardLabels(p);
    final String passageText = _pStr(p, <String>['passage', 'text', 'content']);
    final String meaning =
        _pStr(p, <String>['meaning', 'banglaMeaning', 'translation', 'অর্থ']);
    final List<(String, String)> words = _words;
    final bool _unseenKind = _passageIsUnseen(p);
    final bool _poemKind = passageIsPoem(p);
    // Pattern-এর বাইরের প্রশ্ন এই screen-এ নয় (data থাকে)।
    // আসল (pack) index ধরে রাখা হয়: id-ছাড়া প্রশ্নের stable
    // id index দিয়ে বানানো — filtered index ব্যবহার করলে
    // ভেতরে select করা প্রশ্ন তালিকায় ০ দেখাত (count
    // revert, akter 2026-12-27-au)।
    final bool _hasPattern =
        passagePatternSlots(widget.classNo, _unseenKind, poem: _poemKind)
            .isNotEmpty;
    final List<int> questionIndexes = <int>[
      for (int i = 0; i < _questions.length; i++)
        if (!_hasPattern ||
            passageQuestionSlot(widget.classNo, _unseenKind, _questions[i],
                    poem: _poemKind) !=
                null)
          i,
    ];
    final List<Map<dynamic, dynamic>> questions = <Map<dynamic, dynamic>>[
      for (final int i in questionIndexes) _questions[i],
    ];
    Widget block(String heading, String body,
        {bool bangla = false,
        bool poemText = false,
        required bool shown,
        required VoidCallback onToggle}) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              InkWell(
                onTap: onToggle,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(heading,
                          style: TextStyle(
                              color: kPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w900)),
                    ),
                    Icon(shown ? Icons.expand_less : Icons.expand_more,
                        color: kPrimary),
                  ],
                ),
              ),
              if (shown) ...<Widget>[
                const SizedBox(height: 8),
                Text(body,
                    // English passage Word-এর মতো justified;
                    // বাংলা অর্থ আগের মতোই বাঁয়ে।
                    // Poem board-এর মতো বাঁয়ে, line break হুবহু
                    // (justify নয়, akter 2026-12-27-ay)।
                    textAlign: poemText ? TextAlign.left : TextAlign.justify,
                    style: TextStyle(
                        color: kInk,
                        fontSize: bangla ? 16.5 : 17,
                        // English passage-এর line spacing কমানো হলো
                        // (আগে বেশি ছিল); বাংলা অর্থ মাঝারি।
                        height: bangla ? 1.55 : 1.45)),
              ],
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: kBg,
      bottomNavigationBar: widget.makeMode
          ? selectionCreateBar(context,
              classNo: widget.classNo,
              subject: widget.subject,
              targetSetId: widget.targetSetId)
          : null,
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(head.isEmpty ? 'Passage' : head,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          if (passageText.isNotEmpty)
            IconButton(
              tooltip: tr('Reading mode', 'Reading mode'),
              icon: const Icon(Icons.fullscreen),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PassageFullscreenReadingScreen(
                    title: head.isEmpty ? 'Passage' : head,
                    passage: passageText,
                    meaning: meaning,
                    words: words,
                    labels: labels,
                  ),
                ),
              ),
            ),
          themeModeTopButton(),
          fontSizeTopButton(),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Builder(builder: (BuildContext context) {
            // Lazy: passage/অর্থ/word table header item, প্রশ্ন
            // group অনুযায়ী একটা একটা করে build — সব প্রশ্নের
            // card একসঙ্গে নয় (akter ২০২৬-১২-২৫ audit)।
            final bool unseenPassage = _passageIsUnseen(p);
            final bool poemPassage = passageIsPoem(p);
            final List<String> groupOrder = passagePatternSlots(
                widget.classNo, unseenPassage,
                poem: poemPassage);
            final String? standardWarning =
                seenStandardSelectWarning(widget.classNo, p);
            final List<Object> items = <Object>[
              if (labels.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final String l in labels)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(l,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ),
              if (passageText.isNotEmpty) ...<Object>[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PassageFullscreenReadingScreen(
                          title: head.isEmpty ? 'Passage' : head,
                          passage: passageText,
                          meaning: meaning,
                          words: words,
                          labels: labels,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_outlined),
                    label:
                        Text(tr('Reading mode-এ পড়ো', 'Read in reading mode')),
                  ),
                ),
                block(_poemKind ? 'Poem' : 'Passage', passageText,
                    poemText: _poemKind,
                    shown: _showPassage,
                    onToggle: () =>
                        setState(() => _showPassage = !_showPassage)),
              ],
              // অর্থ passage-এর ঠিক নিচে (akter)।
              block(
                _showMeaning
                    ? tr('বাংলা অর্থ', 'Bangla Meaning')
                    : tr('বাংলা অর্থ দেখুন', 'Show Bangla meaning'),
                meaning.isEmpty
                    ? tr('অর্থ এখনো যোগ হয়নি।', 'Meaning not added yet.')
                    : meaning,
                bangla: true,
                shown: _showMeaning,
                onToggle: () => setState(() => _showMeaning = !_showMeaning),
              ),
              if (words.isNotEmpty)
                Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        InkWell(
                          onTap: () => setState(() => _showWords = !_showWords),
                          child: Row(children: <Widget>[
                            Expanded(
                              child: Text(tr('Word Meaning', 'Word Meaning'),
                                  style: TextStyle(
                                      color: kPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900)),
                            ),
                            Icon(
                                _showWords
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                color: kPrimary),
                          ]),
                        ),
                        if (_showWords) ...<Widget>[
                          const SizedBox(height: 8),
                          wordMeaningTables(words,
                              ink: kInk, border: kBorder, headerBg: kSoft),
                        ],
                      ],
                    ),
                  ),
                ),
              if (widget.makeMode && questions.isNotEmpty)
                StatefulBuilder(
                  builder: (BuildContext context, StateSetter setCard) => Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: <Widget>[
                        ListTile(
                          leading: passageSelectCheckbox(
                            classNo: widget.classNo,
                            subject: widget.subject,
                            passage: p,
                            onChanged: () => setCard(() {}),
                          ),
                          title: Text(
                              _poemKind
                                  ? tr('Poem প্রশ্নপত্রে যাবে',
                                      'Include the poem in the paper')
                                  : tr('Passage প্রশ্নপত্রে যাবে',
                                      'Include the passage in the paper'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(_poemKind
                              ? tr(
                                  'শুধু প্রশ্ন select করলে poem যাবে না — poem আলাদা select করতে হবে',
                                  'Selecting questions alone will not include the poem')
                              : tr(
                                  'শুধু প্রশ্ন select করলে passage যাবে না — passage আলাদা select করতে হবে',
                                  'Selecting questions alone will not include the passage')),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: passageAllQuestionsCheckbox(
                            classNo: widget.classNo,
                            subject: widget.subject,
                            passage: p,
                            onChanged: () => setCard(() {}),
                          ),
                          title: Text(
                              _poemKind
                                  ? tr(
                                      'Standard select — পরীক্ষার সংখ্যায় বাছো',
                                      'Standard select')
                                  : tr(
                                      'Standard select — পরীক্ষার সংখ্যায় বাছো',
                                      'Standard select'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(tr(
                              '${numStr(passageSelectedCount(p, widget.classNo, Store.instance.selectedIds))}/${numStr(passageEffectiveTotal(p, widget.classNo))}টি select করা · নিচে একটা একটা করেও বাছা যাবে',
                              '${passageSelectedCount(p, widget.classNo, Store.instance.selectedIds)}/${passageEffectiveTotal(p, widget.classNo)} selected · or pick one by one below')),
                        ),
                      ],
                    ),
                  ),
                ),
              // SSC Seen: Standard select ১৩টির কম / Q1–Q3
              // missing হলে প্রশ্নের ওপরেই warning (Practice
              // + প্রশ্ন বানানো দুই mode-এই চোখে পড়বে)।
              if (standardWarning != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: kAmberSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kAmber, width: 1.4),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.warning_amber_rounded,
                          color: kAmber, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(standardWarning,
                            style: TextStyle(
                                color: kInk,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                height: 1.4)),
                      ),
                    ],
                  ),
                ),
              if (questions.isNotEmpty) SectionTitle(tr('প্রশ্ন', 'Questions')),
            ];
            // Group একবার হিসাব: প্রতি প্রশ্নে বারবার group scan নয়।
            final Map<String, List<int>> byGroup = <String, List<int>>{};
            for (int i = 0; i < questions.length; i++) {
              final String? slot = passageQuestionSlot(
                  widget.classNo, unseenPassage, questions[i],
                  poem: poemPassage);
              if (slot == null) continue;
              byGroup.putIfAbsent(slot, () => <int>[]).add(i);
            }
            final List<String> effectiveOrder =
                groupOrder.isNotEmpty ? groupOrder : byGroup.keys.toList();
            for (final String group in effectiveOrder) {
              final List<int>? idx = byGroup[group];
              if (idx == null || idx.isEmpty) continue;
              // Group-এর আসল section (Q1/Q2/Q8…) — সবচেয়ে
              // বেশি যেটা আছে সেটাই heading/sample ঠিক করবে।
              final Map<String, int> secCount = <String, int>{};
              for (final int i in idx) {
                final String sec =
                    _pStr(questions[i], <String>['section', 'questionNo'])
                        .toUpperCase()
                        .replaceAll(' ', '');
                secCount[sec] = (secCount[sec] ?? 0) + 1;
              }
              final String section = secCount.entries
                  .reduce((MapEntry<String, int> a, MapEntry<String, int> b) =>
                      b.value > a.value ? b : a)
                  .key;
              final int sample =
                  passageSampleCount(widget.classNo, group, section);
              final bool fold = sample > 0 && idx.length > sample;
              final int extra = fold ? idx.length - sample : 0;
              // Marks section heading-এ একবার (Q3/Q4 দুটোই ৫)।
              final String heading = group.contains('Gap Filling') ||
                      group.contains('Information Transfer')
                  ? '$group · ${tr('পূর্ণমান ৫', '5 marks')}'
                  : group;
              final bool isSummaryGroup = group.contains('Summary');
              // Q8 Poems (akter, 2026-12-27-ay): marks 10
              // heading-এর ডানদিকে একবার, প্রতি প্রশ্নে নয়।
              final bool isPoemGroup = group.contains('Poem');
              final bool isStoryGroup = group.contains('Stories');
              if (isSummaryGroup || isPoemGroup || isStoryGroup) {
                // Q5 Summary (akter, 2026-12-27-av): marks 10
                // heading-এর একদম ডানদিকে একবারই, প্রতি
                // প্রশ্নে নয় — আগে heading-এ marks-ই ছিল না।
                String summaryMarks = isPoemGroup ? '10' : '10';
                for (final EnglishPatternSlot s
                    in englishPatternSlots(widget.classNo, widget.subject)) {
                  if (s.q == group.split(' ·').first &&
                      s.label.contains('Summary')) {
                    summaryMarks = s.marksText;
                    break;
                  }
                }
                items.add(Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(heading,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: kPrimary)),
                      ),
                      const SizedBox(width: 12),
                      Text(summaryMarks,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: kPrimary)),
                    ],
                  ),
                ));
              } else {
                items.add(SectionTitle(fold
                    ? '$heading · ${tr('sample ${numStr(sample)}টা + Extra ${numStr(extra)}টা', 'sample $sample + Extra $extra')}'
                    : heading));
              }
              // Q1/Q2 item label a, b, c…; Summary card-এ
              // pack index নম্বর নয় (heading-এই Q5 আছে, Q4
              // টেবিলের মতোই); অন্য group-এ আগের ধারাবাহিক
              // নম্বরই থাকবে।
              final bool lettered = sample > 0 || group.contains('Gap Filling');
              void addRange(int from, int to) {
                for (int pos = from; pos < to; pos++) {
                  // (প্রশ্ন, আসল pack index, label) — select id
                  // আসল index দিয়েই, filtered অবস্থান দিয়ে নয়।
                  items.add((
                    questions[idx[pos]],
                    questionIndexes[idx[pos]],
                    isSummaryGroup
                        ? ''
                        : lettered
                            ? passageItemLabel(pos)
                            : null,
                  ));
                }
              }

              if (group.contains('Information Transfer')) {
                // প্রতি টেবিল আলাদা card (audit 2026-12-26):
                // নিজের instruction + pipe টেবিল, এক checkbox,
                // এক AnswerToggle। একটাই টেবিল হলেও একই রূপ —
                // Practice/Make/paper-এ একই দেখায়।
                for (final InformationTransferGroup g
                    in informationTransferGroups(widget.classNo, p)) {
                  items.add(_informationTransferTable(g));
                }
              } else if (!fold) {
                addRange(0, idx.length);
              } else {
                addRange(0, sample);
                final bool expanded = _expandedPassageGroups.contains(group);
                items.add(Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      if (expanded) {
                        _expandedPassageGroups.remove(group);
                      } else {
                        _expandedPassageGroups.add(group);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(children: <Widget>[
                        Expanded(
                          child: Text(
                            expanded
                                ? tr('Extra $heading লুকাও',
                                    'Hide Extra $heading')
                                : tr(
                                    'Extra $heading · আরো ${numStr(extra)}টা দেখো',
                                    'Extra $heading · show $extra more'),
                            style: TextStyle(
                                color: kPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                        Icon(expanded ? Icons.expand_less : Icons.expand_more,
                            color: kPrimary),
                      ]),
                    ),
                  ),
                ));
                if (expanded) addRange(sample, idx.length);
              }
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
              cacheExtent: 900,
              itemCount: items.length,
              itemBuilder: (BuildContext context, int i) {
                final Object item = items[i];
                if (item is Widget) return item;
                final (Map<dynamic, dynamic> q, int index, String? label) =
                    item as (Map<dynamic, dynamic>, int, String?);
                // Tap-এ শুধু এই card rebuild: পুরো passage/table/
                // সব প্রশ্ন আবার build/layout নয়।
                return RepaintBoundary(
                  child: StatefulBuilder(
                    builder: (BuildContext context, StateSetter setCard) {
                      return _questionCard(q, index, passageText,
                          label: label, refreshCard: () => setCard(() {}));
                    },
                  ),
                );
              },
            );
          }),
        ),
      ),
    );
  }

  /// Information Transfer-এর একটা টেবিল (audit
  /// 2026-12-26): board instruction ওপরে একবার bold,
  /// তার নিচে আসল pipe টেবিল (table item-এর stem হুবহু,
  /// instruction লাইনটা header-এই আছে বলে দ্বিতীয়বার
  /// নয়), Make mode-এ এক checkbox, Practice-এ এক
  /// AnswerToggle। Legacy short-row group-ও একই card-এ
  /// No./Information টেবিল হয়ে আসে।
  Widget _informationTransferTable(InformationTransferGroup group) {
    final Question whole = informationTransferGroupQuestion(
        widget.passage, widget.classNo, widget.subject, group);
    final String tableStem =
        splitQuestionInstruction(whole.stem)?.body ?? whole.stem;
    final TextStyle inkStyle = TextStyle(
        color: kInk, fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.5);
    return StatefulBuilder(
      builder: (BuildContext context, StateSetter setTable) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (widget.makeMode)
                    Checkbox(
                      value: Store.instance.selectedIds.contains(group.wholeId),
                      activeColor: kAmber,
                      onChanged: (_) {
                        toggleInformationTransferGroup(
                            classNo: widget.classNo,
                            subject: widget.subject,
                            passage: widget.passage,
                            group: group);
                        setTable(() {});
                      },
                    ),
                  Expanded(
                    child: Text(
                        tr('নিচের টেবিলটি passage-এর তথ্য দিয়ে পূরণ করো। (পুরো টেবিল একসঙ্গে select হবে)',
                            'Complete the table below with information from the passage. (The whole table is selected together)'),
                        style: TextStyle(
                            color: kInk,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            height: 1.45)),
                  ),
                  // Board name+year একবার, একদম ডানদিকে;
                  // per-question marks নয় (heading-এ ৫)।
                  if (whole.board.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, top: 2),
                      child: Text(
                          whole.year.isEmpty
                              ? boardTitle(whole.board)
                              : '${boardTitle(whole.board)} ${whole.year}',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              color: kMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
              if (false)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                  child: Text(group.sourceLabel,
                      style: TextStyle(
                          color: kMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ),
              const SizedBox(height: 10),
              MathText(tableStem, style: inkStyle),
              if (whole.answer.isNotEmpty)
                AnswerToggle(answer: whole.answer, question: whole),
            ],
          ),
        ),
      ),
    );
  }

  Widget _questionCard(Map<dynamic, dynamic> q, int index, String passageText,
      {String? label, VoidCallback? refreshCard}) {
    final String stem = _pStr(q, <String>['stem', 'question']);
    // Q5 Summary (akter, 2026-12-27-av): board+year card-এর
    // একদম ডানদিকে একবারই — stem-এর ভেতরের [Board year]
    // বাদ, নিচে বাঁয়ে আবার নয়। প্রশ্নে board না থাকলে
    // passage-এরটাই।
    final String? cardSlot = passageQuestionSlot(
        widget.classNo, _passageIsUnseen(widget.passage), q,
        poem: passageIsPoem(widget.passage));
    final bool isSummaryCard = cardSlot?.contains('Summary') ?? false;
    final List<String> ownLabels = _passageSourceLabels(q);
    final List<String> boardLabels = ownLabels.isNotEmpty
        ? ownLabels
        : isSummaryCard
            ? _passageSourceLabels(widget.passage)
            : const <String>[];
    final String displayStem =
        isSummaryCard ? stripEmbeddedBoardTag(stem, widget.classNo) : stem;
    final dynamic rawOptions = q['options'];
    final List<String> options = rawOptions is List
        ? rawOptions.map((dynamic e) => e.toString()).toList()
        : <String>[];
    final String answer = _pStr(q, <String>['answer']);
    final String id = _pStr(q, <String>['id']).isEmpty
        ? _stablePassageId(widget.classNo, passageText, index)
        : _pStr(q, <String>['id']);
    final int? picked = _picked[index];
    int? correct;
    for (int i = 0; i < options.length; i++) {
      if (options[i].trim().toLowerCase() == answer.trim().toLowerCase()) {
        correct = i;
      }
    }
    if (correct == null && answer.length == 1) {
      final int c = 'abcd'.indexOf(answer.toLowerCase());
      if (c >= 0 && c < options.length) correct = c;
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (widget.makeMode)
                  ValueListenableBuilder<bool>(
                    valueListenable: Store.instance.selectionNotifier(id),
                    builder: (BuildContext context, bool value, Widget? _) =>
                        Checkbox(
                      value: value,
                      activeColor: kAmber,
                      onChanged: (_) async {
                        await _toggleSelect(q, index, passageText,
                            refreshScreen: false);
                        refreshCard?.call();
                      },
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (label == null || label.isNotEmpty) ...<Widget>[
                        Text(label ?? '${numStr(index + 1)}.',
                            style: TextStyle(
                                color: kPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w900)),
                        const SizedBox(height: 2),
                      ],
                      // MathText: Matching/Information/Flow
                      // Chart/Cloze টেবিল এখানেও আসল টেবিলে
                      // (আগে plain Text-এ একটানা লেখা হতো)।
                      MathText(displayStem,
                          style: TextStyle(
                              color: kInk,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              height: 1.55)),
                    ],
                  ),
                ),
                if (isSummaryCard && boardLabels.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 2),
                    child: Text(boardLabels.join(' · '),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            color: kMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            if (!isSummaryCard && _passageSourceLabels(q).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_passageSourceLabels(q).join(' · '),
                    style: TextStyle(
                        color: kMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
              ),
            if (options.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              for (int i = 0; i < options.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: widget.makeMode
                      ? () async {
                          await _toggleSelect(q, index, passageText,
                              refreshScreen: false);
                          refreshCard?.call();
                        }
                      : () {
                          _picked[index] = i;
                          if (refreshCard != null) {
                            refreshCard();
                          } else {
                            setState(() {});
                          }
                        },
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: picked != null && correct == i
                          ? kGoodBg
                          : picked == i && correct != null && correct != i
                              ? kBadBg
                              : kSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: picked != null && correct == i
                              ? kGood
                              : picked == i && correct != null && correct != i
                                  ? kBad
                                  : kBorder),
                    ),
                    child: Row(children: <Widget>[
                      optionCircleLetter(
                          i < optionLettersForSubject(widget.subject).length
                              ? optionLettersForSubject(widget.subject)[i]
                              : numStr(i + 1),
                          filled: picked == i),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(options[i],
                              textAlign: options[i].trim().length >= 40
                                  ? TextAlign.justify
                                  : TextAlign.start,
                              style: TextStyle(color: kInk, fontSize: 15))),
                    ]),
                  ),
                ),
            ],
            if (answer.isNotEmpty)
              AnswerToggle(
                  answer: answer,
                  explanation: _pStr(q, <String>['explanation'])),
          ],
        ),
      ),
    );
  }
}

/// English passage fullscreen reading mode — PDF পৃষ্ঠার মতো
/// সাদা পেজে বড় justified লেখা, pinch zoom, font ছোট/বড়,
/// বাংলা অর্থ default লুকানো (চাপলেই আসবে), word meaning নিচে।
/// ছোট screen-এ passage পড়ার কষ্ট দূর করতে (akter)।
class PassageFullscreenReadingScreen extends StatefulWidget {
  const PassageFullscreenReadingScreen({
    super.key,
    required this.title,
    required this.passage,
    required this.meaning,
    required this.words,
    required this.labels,
  });
  final String title;
  final String passage;
  final String meaning;
  final List<(String, String)> words;
  final List<String> labels;
  @override
  State<PassageFullscreenReadingScreen> createState() =>
      _PassageFullscreenReadingScreenState();
}

class _PassageFullscreenReadingScreenState
    extends State<PassageFullscreenReadingScreen> {
  // আগেরবার বাছা মাপ Store থেকে — প্রতি entry-তে 19 নয়।
  double _fontSize = Store.instance.readingFontSize;
  bool _showMeaning = false;
  bool _showWords = false;

  void _setFontSize(double size) {
    final double next = size.clamp(15, 28);
    setState(() => _fontSize = next);
    // সেভ পেছনে; tap সঙ্গে সঙ্গে কাজ করবে।
    unawaited(Store.instance.setReadingFontSize(next));
  }

  @override
  Widget build(BuildContext context) {
    const Color paper = Color(0xFFFFFFFF);
    const Color ink = Color(0xFF1A1A1A);
    final TextStyle passageStyle = TextStyle(
      color: ink,
      fontSize: _fontSize,
      height: 1.5,
      fontFamily: 'LiberationSerif',
      // Passage screen-এর theme fallback-এর হুবহু একই —
      // বাংলা অর্থ/শব্দার্থে Hind Siliguri-ও পাবে।
      fontFamilyFallback: const <String>[
        'SolaimanLipi',
        'HindSiliguri',
        'serif'
      ],
    );
    return Scaffold(
      backgroundColor: const Color(0xFF3A3F44),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.fullscreen_exit),
          tooltip: tr('বন্ধ করো', 'Close'),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: tr('লেখা ছোট', 'Smaller text'),
            icon: const Icon(Icons.text_decrease),
            onPressed: () => _setFontSize(_fontSize - 1),
          ),
          IconButton(
            tooltip: tr('লেখা বড়', 'Larger text'),
            icon: const Icon(Icons.text_increase),
            onPressed: () => _setFontSize(_fontSize + 1),
          ),
        ],
      ),
      // Web mouse wheel = up/down scroll, not zoom (akter);
      // text zoom stays on the +/- buttons above.
      // বাছা মাপটাই আসল মাপ: global fontScale (Very Small–
      // Extra large) দিয়ে আবার গুণ হবে না।
      body: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(28, 32, 28, 36),
                decoration: BoxDecoration(
                  color: paper,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                        color: Colors.black45,
                        blurRadius: 18,
                        offset: Offset(0, 6)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(widget.title,
                        textAlign: TextAlign.center,
                        style: passageStyle.copyWith(
                            fontSize: _fontSize + 3,
                            fontWeight: FontWeight.w800)),
                    if (widget.labels.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Center(
                        child: Text(widget.labels.join(' · '),
                            textAlign: TextAlign.center,
                            style: passageStyle.copyWith(
                                fontSize: 13,
                                color: const Color(0xFF555555),
                                fontWeight: FontWeight.w700)),
                      ),
                    ],
                    const SizedBox(height: 10),
                    const Divider(color: ink, thickness: 1.2),
                    const SizedBox(height: 14),
                    SelectableText(widget.passage,
                        textAlign: TextAlign.justify, style: passageStyle),
                    const SizedBox(height: 20),
                    InkWell(
                      onTap: () => setState(() => _showMeaning = !_showMeaning),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                                _showMeaning
                                    ? tr('বাংলা অর্থ', 'Bangla Meaning')
                                    : tr('বাংলা অর্থ দেখুন',
                                        'Show Bangla meaning'),
                                style: passageStyle.copyWith(
                                    fontSize: 16, fontWeight: FontWeight.w800)),
                          ),
                          Icon(
                              _showMeaning
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              color: ink),
                        ],
                      ),
                    ),
                    if (_showMeaning) ...<Widget>[
                      const SizedBox(height: 8),
                      SelectableText(
                          widget.meaning.isEmpty
                              ? tr('অর্থ এখনো যোগ হয়নি।',
                                  'Meaning not added yet.')
                              : widget.meaning,
                          textAlign: TextAlign.justify,
                          style: passageStyle.copyWith(
                              fontSize: _fontSize - 1, height: 1.6)),
                    ],
                    if (widget.words.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 22),
                      InkWell(
                        onTap: () => setState(() => _showWords = !_showWords),
                        child: Row(children: <Widget>[
                          Expanded(
                            child: Text(tr('Word Meaning', 'Word Meaning'),
                                style: passageStyle.copyWith(
                                    fontSize: 16, fontWeight: FontWeight.w800)),
                          ),
                          Icon(
                              _showWords
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              color: ink),
                        ]),
                      ),
                      if (_showWords) ...<Widget>[
                        const SizedBox(height: 8),
                        wordMeaningTables(widget.words,
                            ink: ink,
                            border: const Color(0xFF9A9A9A),
                            headerBg: const Color(0xFFF0F0F0),
                            fontSize: _fontSize - 3),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// সূত্র: Class 6–Admission, বিষয় অনুযায়ী pack একবার ডাউনলোড,
/// তারপর ফোন storage (SharedPreferences) থেকে অফলাইনে পড়া।
/// বিষয় → অধ্যায়ের তালিকা → ওই অধ্যায়ের সূত্র।
/// শুধু upload করা বিষয়ই দেখাবে — upload হয়নি এমন বিষয় লুকানো
/// থাকবে (akter, ২০২৬-১২-২০)। কোন pack আছে তা bucket list করে
/// জানা হয়; ফোনে ডাউনলোড করা বিষয় অফলাইনেও দেখাবে।
/// JSON format: {"classNo":11,"subject":"...","version":1,
///  "chapters":[{"chapter":"...","formulas":[
///   {"title":"...","formula":"v = u + at",
///    "symbols":[{"symbol":"v","meaning":"শেষ বেগ"}]}]}]}
/// যেসব বিষয়ে সত্যিই সূত্র upload আছে (formula pack v7,
/// ২০২৬-১২-২০)। List আনা না গেলেও সূত্রে শুধু এই বিষয়গুলোই
/// দেখাবে — বাংলা ১ম পত্রের মতো সূত্রহীন বিষয় কখনো নয়
/// (akter, ২০২৬-১২-২২)। নতুন pack upload হলে bucket list
/// থেকে সেটাও যোগ হবে।
const Map<int, List<String>> kFormulaSubjects = <int, List<String>>{
  6: <String>['গণিত', 'বিজ্ঞান'],
  7: <String>['গণিত', 'বিজ্ঞান'],
  8: <String>['গণিত', 'বিজ্ঞান'],
  9: <String>[
    'গণিত',
    'উচ্চতর গণিত',
    'পদার্থবিজ্ঞান',
    'রসায়ন',
    'জীববিজ্ঞান',
    'তথ্য ও যোগাযোগ প্রযুক্তি',
    'হিসাববিজ্ঞান',
    'ফিন্যান্স ও ব্যাংকিং',
  ],
  11: <String>[
    'উচ্চতর গণিত ১ম পত্র',
    'উচ্চতর গণিত ২য় পত্র',
    'পদার্থবিজ্ঞান ১ম পত্র',
    'পদার্থবিজ্ঞান ২য় পত্র',
    'রসায়ন ১ম পত্র',
    'রসায়ন ২য় পত্র',
    'জীববিজ্ঞান ১ম পত্র',
    'জীববিজ্ঞান ২য় পত্র',
    'তথ্য ও যোগাযোগ প্রযুক্তি',
    'হিসাববিজ্ঞান ১ম পত্র',
    'হিসাববিজ্ঞান ২য় পত্র',
    'ফিন্যান্স, ব্যাংকিং ও বীমা ১ম পত্র',
    'ফিন্যান্স, ব্যাংকিং ও বীমা ২য় পত্র',
  ],
  // Admission সূত্র Intermediate-এর pack থেকেই link করা
  // (duplicate upload নয়); শর্টকাট আলাদা Admission pack-এ।
  13: <String>[
    'উচ্চতর গণিত ১ম পত্র',
    'উচ্চতর গণিত ২য় পত্র',
    'পদার্থবিজ্ঞান ১ম পত্র',
    'পদার্থবিজ্ঞান ২য় পত্র',
    'রসায়ন ১ম পত্র',
    'রসায়ন ২য় পত্র',
    'জীববিজ্ঞান ১ম পত্র',
    'জীববিজ্ঞান ২য় পত্র',
    'তথ্য ও যোগাযোগ প্রযুক্তি',
    'হিসাববিজ্ঞান ১ম পত্র',
    'হিসাববিজ্ঞান ২য় পত্র',
    'ফিন্যান্স, ব্যাংকিং ও বীমা ১ম পত্র',
    'ফিন্যান্স, ব্যাংকিং ও বীমা ২য় পত্র',
  ],
};

/// সূত্রে দেখানো বিষয়: built-in সূত্রের বিষয় + bucket-এ
/// upload থাকা + ফোনে download করা — এর বাইরে কিছু নয়।
List<String> visibleFormulaSubjects({
  required int classNo,
  required List<String> allSubjects,
  required bool Function(String subject) isUploadedOrCached,
  required bool englishVersion,
}) {
  final List<String> builtin = subjectsForVersion(
      kFormulaSubjects[classNo] ?? const <String>[],
      englishVersion: englishVersion);
  final Set<String> keep = <String>{...builtin};
  for (final String sub in allSubjects) {
    if (isUploadedOrCached(sub)) keep.add(sub);
  }
  final List<String> out = <String>[
    for (final String sub in allSubjects)
      if (keep.contains(sub)) sub,
    for (final String sub in builtin)
      if (!allSubjects.contains(sub)) sub,
  ];
  return out;
}

/// অধ্যায় download করে রাখার prefs key।
String formulaChapterKey(int classNo, String subject, String chapter) =>
    'formula_chapter_${classNo}_${subject}_$chapter';

/// Admission শর্টকাট/ট্রিকস (akter, ২০২৬-১২-২৪): সূত্র pack-এর
/// ভেতরেই kind='shortcut'/'trick' entry — আলাদা bucket/SQL
/// লাগে না। Upload JSON-এ একই chapters[]-এ
/// {"title":"...","formula":"ট্রিকসের লেখা","kind":"shortcut",
///  "note":"...","example":"..."} দিলেই হবে।
bool isShortcutEntry(Map<dynamic, dynamic> f) {
  final String k = '${f['kind'] ?? f['type'] ?? ''}'.trim().toLowerCase();
  return k == 'shortcut' || k == 'trick' || k == 'shortcuts' || k == 'tricks';
}

class FormulaHomeScreen extends StatefulWidget {
  const FormulaHomeScreen({super.key});
  @override
  State<FormulaHomeScreen> createState() => _FormulaHomeScreenState();
}

class _FormulaHomeScreenState extends State<FormulaHomeScreen> {
  // Session cache: সূত্রে আবার ঢুকলে bucket list (৬টা network
  // call) আবার নয়, আর খোলা বিষয়ের pack-ও memory থেকে —
  // আগে প্রতি entry-তে list + প্রতি বিষয়ে পুরো pack আবার
  // download হতো, সেটাই সূত্রে ঢোকা ধীর করত
  // (akter, ২০২৬-১২-২৪)। Refresh বাটনে জোর করে নতুন list।
  static final Map<int, Set<String>> _sessionUploaded = <int, Set<String>>{};
  static final Map<String, String> _sessionPacks = <String, String>{};
  static bool _sessionListLoaded = false;
  static final Set<String> _sessionRefreshed = <String>{};

  int _classNo = homeJuniorSection.value ? 6 : 11;
  // বাংলা/English Version menu: default বাংলা (akter, ২০২৬-১২-২২)।
  bool _englishVersion = false;
  bool _shortcutMode = false;
  final Set<String> _cached = <String>{};
  final Set<String> _busy = <String>{};

  /// classNo → bucket-এ upload থাকা pack file-এর নাম।
  final Map<int, Set<String>> _uploaded = <int, Set<String>>{};
  bool _loadingList = true;
  bool _listFailed = false;

  static List<int> get _classes =>
      homeJuniorSection.value ? const <int>[6, 7, 8] : const <int>[9, 11, 13];
  static Color get _accent => kPrimary;

  String _key(int c, String sub) => 'formula_pack_${c}_$sub';

  /// Admission সূত্র = Intermediate pack link; শর্টকাট =
  /// Admission-এর নিজের pack (ভবিষ্যতের আসল Admission ট্রিকস)।
  int get _packClassNo => (_classNo == 13 && !_shortcutMode) ? 11 : _classNo;

  List<String> _allSubjects(int classNo) {
    final Set<String> out = <String>{};
    for (final String d in const <String>[
      'সাধারণ',
      'বিজ্ঞান',
      'মানবিক',
      'ব্যবসায় শিক্ষা'
    ]) {
      out.addAll(subjectsFor(classNo, d));
    }
    // Version অনুযায়ী: English Version-এ English নামের বই,
    // বাংলা Version-এ বাংলা বই — মিশবে না।
    return subjectsForVersion(out.toList(), englishVersion: _englishVersion);
  }

  bool _isUploaded(int classNo, String subject) {
    if (_cached.contains(_key(classNo, subject))) return true;
    if (_cached.any(
        (String k) => k.startsWith('formula_chapter_${classNo}_${subject}_'))) {
      return true;
    }
    final String file = formulaPackPath(classNo, subject).split('/').last;
    return _uploaded[classNo]?.contains(file) ?? false;
  }

  /// শুধু সূত্র আছে এমন বিষয় — list ব্যর্থ হলেও সব বিষয় নয়।
  List<String> _visibleSubjects(int classNo) => visibleFormulaSubjects(
        classNo: classNo,
        allSubjects: _allSubjects(classNo),
        isUploadedOrCached: (String sub) => _isUploaded(classNo, sub),
        englishVersion: _englishVersion,
      );

  List<int> get _visibleClasses =>
      _classes.where((int c) => _visibleSubjects(c).isNotEmpty).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _loadCached();
    if (_sessionListLoaded) {
      // এই session-এ list একবার এসেছে — আবার network নয়।
      if (mounted) {
        setState(() {
          _uploaded.addAll(_sessionUploaded);
          _loadingList = false;
          _listFailed = false;
          _pickVisibleClass();
        });
      }
      return;
    }
    await _refreshUploaded();
  }

  Future<void> _loadCached() async {
    // বড় prefs ফাইল (MB-এর question cache) পড়তে আটকালে
    // সূত্রের তালিকাই আসত না — ২ সেকেন্ডে ছেড়ে দাও,
    // built-in বিষয় + bucket list দিয়েই চলবে।
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return;
    }
    final SharedPreferences? loadedPrefs = prefs;
    if (!mounted || loadedPrefs == null) return;
    setState(() {
      _cached
        ..clear()
        ..addAll(loadedPrefs.getKeys().where((String k) =>
            k.startsWith('formula_pack_') || k.startsWith('formula_chapter_')));
      // আগেরবার জানা upload তালিকা — অফলাইনেও বিষয় হারাবে না।
      for (final int c in _classes) {
        final List<String>? known =
            loadedPrefs.getStringList('formula_uploaded_$c');
        if (known != null) _uploaded[c] = known.toSet();
      }
      _pickVisibleClass();
    });
  }

  void _pickVisibleClass() {
    final List<int> visible = _visibleClasses;
    if (visible.isNotEmpty && !visible.contains(_classNo)) {
      _classNo = visible.first;
    }
  }

  Future<void> _refreshUploaded() async {
    if (mounted) {
      setState(() {
        _loadingList = true;
        _listFailed = false;
      });
    }
    bool anyOk = false;
    try {
      // সামগ্রিক watchdog: যেকোনো একটা call আটকে থাকলেও
      // ৬ সেকেন্ডে loading শেষ — spinner চিরকাল ঘুরবে না।
      await Future.wait<void>(_classes.map((int c) async {
        final Set<String>? names = await uploadedFormulaPackNames(c);
        // list ব্যর্থ হলে (অফলাইন/timeout) আগের জানা তালিকাই থাকবে।
        if (names != null) {
          anyOk = true;
          _uploaded[c] = names;
          // Cache লেখা পেছনে — বড় prefs লেখার অপেক্ষায়
          // তালিকা আটকাবে না।
          unawaited(SharedPreferences.getInstance().then(
              (SharedPreferences prefs) => prefs.setStringList(
                  'formula_uploaded_$c', names.toList()..sort())));
        }
      })).timeout(const Duration(seconds: 12), onTimeout: () => <void>[]);
    } catch (_) {
      // যাই হোক, loading চিরকাল ঘুরবে না।
    } finally {
      if (anyOk) {
        _sessionUploaded
          ..clear()
          ..addAll(_uploaded);
        _sessionListLoaded = true;
      }
      if (mounted) {
        setState(() {
          _loadingList = false;
          _listFailed = !anyOk;
          _pickVisibleClass();
        });
      }
    }
  }

  /// বিষয় খোলা: ফোনে/memory-তে pack থাকলে সঙ্গে সঙ্গে
  /// খুলবে, network-এর অপেক্ষা নয় (akter, ২০২৬-১২-২৪:
  /// সূত্রে ঢোকা খুব ধীর)। আগে প্রতি tap-এ পুরো pack আবার
  /// download হতো আর cache-এ লেখাই হতো না, তাই প্রতিবারই
  /// একই অপেক্ষা। এখন download করা pack cache-এ থাকে,
  /// পেছনে চুপচাপ নতুন version এলে cache বদলে যায় —
  /// পরেরবার খুললে নতুনটাই দেখাবে। Cache না থাকলেই শুধু
  /// download-এর অপেক্ষা। জোর করে নতুন আনতে বিষয়ের পাশের
  /// refresh বাটন।
  Future<void> _openSubject(String subject,
      {bool forceDownload = false}) async {
    final String key = _key(_packClassNo, subject);
    if (_busy.contains(key)) return;
    // Click-এর সঙ্গে সঙ্গে busy — আগে বড় prefs পড়া শেষ
    // না হলে click-এ কিছুই হতো না, সূত্র 'vanish' মনে
    // হতো (akter, ২০২৬-১২-২৪, তিনবার)।
    if (mounted) setState(() => _busy.add(key));
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      prefs = null; // cache ছাড়াই সরাসরি download হবে
    }
    String? cached = _sessionPacks[key] ?? prefs?.getString(key);
    // Session-এ একবার যাচাই করা pack আবার parse নয় — tap-এর
    // মুহূর্তে বড় JSON parse-ই পুরনো ফোনে আটকাত (ANR loop)।
    bool usable(String? j) =>
        j != null &&
        j.isNotEmpty &&
        (_sessionPacks[key] == j ||
            _shortcutMode ||
            _formulaChapters(j).isNotEmpty);
    if (!usable(cached)) {
      cached = null;
      _sessionPacks.remove(key);
    }
    if ((cached == null || cached.isEmpty) && !forceDownload && prefs != null) {
      // পুরনো download করা অধ্যায়গুলো মিলিয়ে (offline)।
      cached = _packFromDownloadedChapters(prefs, subject);
      if (!usable(cached)) cached = null;
    }
    if (!forceDownload && cached != null && cached.isNotEmpty) {
      _sessionPacks[key] = cached;
      if (mounted) {
        setState(() => _busy.remove(key));
        _open(subject, cached);
      }
      // পেছনে নতুন version দেখা: screen আটকায় না, ব্যর্থ
      // হলে cache-এরটাই থাকে।
      unawaited(_refreshPackInBackground(subject, key, cached));
      return;
    }
    try {
      String? json;
      try {
        json = await downloadFormulaPack(_packClassNo, subject)
            .timeout(const Duration(seconds: 25));
        if (json != null &&
            json.isNotEmpty &&
            !_shortcutMode &&
            _formulaChapters(json).isEmpty) json = null;
      } catch (_) {
        json = null;
      }
      if (json == null || json.isEmpty) {
        json = cached ??
            (prefs == null
                ? null
                : _packFromDownloadedChapters(prefs, subject));
      }
      if (json == null || json.isEmpty) throw Exception('empty');
      _sessionPacks[key] = json;
      // আগে screen খোলো, cache লেখা পেছনে — বড় prefs-এ
      // setString await করলেই সূত্র খুলত না (আসল কারণ)।
      if (mounted) _open(subject, json);
      if (prefs != null) unawaited(_savePackCache(prefs, key, json));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr(
                'সূত্র আনা যায়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
                'Could not load formulas — check internet and retry'))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _savePackCache(
      SharedPreferences prefs, String key, String json) async {
    _sessionPacks[key] = json;
    try {
      await prefs.setString(key, json);
    } catch (_) {
      // Cache লেখা ব্যর্থ হলেও এই session-এ memory-তে আছে।
    }
    if (mounted && !_cached.contains(key)) {
      setState(() => _cached.add(key));
    }
  }

  Future<void> _refreshPackInBackground(
      String subject, String key, String cached) async {
    // এক session-এ একবারই পেছনে refresh, আর খোলার animation
    // শেষ হওয়ার পর — প্রতি tap-এ download/parse নয়।
    if (!_sessionRefreshed.add(key)) return;
    await Future<void>.delayed(const Duration(seconds: 2));
    try {
      final String? fresh = await downloadFormulaPack(_packClassNo, subject)
          .timeout(const Duration(seconds: 30));
      if (fresh == null || fresh.isEmpty || fresh == cached) return;
      jsonDecode(fresh);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await _savePackCache(prefs, key, fresh);
    } catch (_) {
      // Offline/ধীর server: cache-এর pack-ই চলবে।
    }
  }

  String? _packFromDownloadedChapters(SharedPreferences prefs, String subject) {
    final String prefix = 'formula_chapter_${_packClassNo}_${subject}_';
    final List<Map<String, dynamic>> chapters = <Map<String, dynamic>>[];
    for (final String k in prefs.getKeys()) {
      if (!k.startsWith(prefix)) continue;
      final String? raw = prefs.getString(k);
      if (raw == null) continue;
      try {
        final Object? d = jsonDecode(raw);
        if (d is Map && d['chapters'] is List) {
          for (final Object? ch in d['chapters'] as List) {
            if (ch is Map) {
              chapters.add(Map<String, dynamic>.from(ch));
            }
          }
        }
      } catch (_) {}
    }
    if (chapters.isEmpty) return null;
    return jsonEncode(<String, dynamic>{
      'classNo': _classNo,
      'subject': subject,
      'chapters': chapters,
    });
  }

  void _open(String subject, String json) {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => FormulaPackScreen(
            classNo: _classNo,
            subject: subject,
            json: json,
            shortcutMode: _classNo == 13 && _shortcutMode)));
  }

  Widget _subjectCard(String sub) {
    final bool cached = _isUploaded(_classNo, sub) &&
        (_cached.contains(_key(_classNo, sub)) ||
            _cached.any((String k) =>
                k.startsWith('formula_chapter_${_classNo}_${sub}_')));
    final bool busy = _busy.contains(_key(_packClassNo, sub));
    return subjectRow(
      subject: sub,
      title: sub,
      subtitle: cached
          ? tr('পড়ো · অফলাইনও চলবে', 'Read · works offline too')
          : tr('পড়ো', 'Read'),
      onTap: busy ? null : () => _openSubject(sub),
      trailing: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (cached)
                  IconButton(
                    tooltip: tr('নতুন সূত্র আনো', 'Fetch latest formulas'),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.refresh, size: 19, color: kMuted),
                    onPressed: () => _openSubject(sub, forceDownload: true),
                  ),
                Icon(cached ? Icons.offline_pin : Icons.chevron_right,
                    size: 20, color: cached ? kGood : kMuted),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // List আনা না গেলেও সব বিষয় নয় — শুধু সূত্রের বিষয়ই
    // (built-in তালিকা), বাংলা ১ম পত্র কখনো নয়।
    final List<int> visibleClasses = _visibleClasses;
    final List<String> subjects = _visibleSubjects(_classNo);
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(tr('সূত্র', 'Formulas')),
        actions: <Widget>[
          fontSizeTopButton(),
          managementButton(context),
          IconButton(
            tooltip: tr('আবার দেখো', 'Refresh'),
            icon: const Icon(Icons.refresh),
            onPressed: _loadingList ? null : _refreshUploaded,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            children: <Widget>[
              // সুন্দর header ব্যানার
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[kPrimary, kPrimary2, kPrimary2],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                        color: kPrimary.withValues(alpha: 0.33),
                        blurRadius: 16,
                        offset: Offset(0, 8)),
                  ],
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: kOnPrimary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color: kOnPrimary.withValues(alpha: 0.45)),
                      ),
                      child: Icon(Icons.functions, color: kOnPrimary, size: 34),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(tr('সব সূত্র এক জায়গায়', 'All formulas'),
                              style: TextStyle(
                                  color: kOnPrimary,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 3),
                          Text(
                              tr('অধ্যায়ে ঢুকে চাইলে download করে রাখা যাবে — পরে ইন্টারনেট ছাড়াই পড়া যাবে।',
                                  'Open a chapter and download it to read offline.'),
                              style: TextStyle(
                                  color: kOnPrimary.withValues(alpha: 0.9),
                                  fontSize: 12.5,
                                  height: 1.35)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              VersionMenu(
                englishVersion: _englishVersion,
                onChanged: (bool v) => setState(() {
                  _englishVersion = v;
                  _pickVisibleClass();
                }),
              ),
              const SizedBox(height: 14),
              if (_classNo == 13) ...<Widget>[
                SegmentedButton<bool>(
                  segments: <ButtonSegment<bool>>[
                    ButtonSegment<bool>(
                        value: false,
                        icon: const Icon(Icons.functions, size: 18),
                        label: Text(tr('সূত্র', 'Formulas'))),
                    ButtonSegment<bool>(
                        value: true,
                        icon: const Icon(Icons.bolt, size: 18),
                        label: Text(tr('শর্টকাট/ট্রিকস', 'Shortcuts/Tricks'))),
                  ],
                  selected: <bool>{_shortcutMode},
                  onSelectionChanged: (Set<bool> v) =>
                      setState(() => _shortcutMode = v.first),
                ),
                const SizedBox(height: 14),
              ],
              if (_loadingList && subjects.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Column(
                    children: <Widget>[
                      CircularProgressIndicator(color: _accent),
                      const SizedBox(height: 12),
                      Text(
                          tr('কোন বিষয়ের সূত্র আপলোড হয়েছে দেখা হচ্ছে…',
                              'Checking uploaded formulas…'),
                          style: TextStyle(color: kMuted, fontSize: 13)),
                    ],
                  ),
                )
              else if (subjects.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Column(
                    children: <Widget>[
                      Icon(Icons.functions,
                          size: 52, color: kMuted.withValues(alpha: 0.6)),
                      const SizedBox(height: 10),
                      Text(
                          _listFailed
                              ? tr('সূত্রের তালিকা আনা যায়নি',
                                  'Could not load formula list')
                              : tr('এখনো কোনো সূত্র আপলোড হয়নি',
                                  'No formulas uploaded yet'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: kInk,
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(
                          _listFailed
                              ? tr('ইন্টারনেট দেখে আবার চেষ্টা করো।',
                                  'Check internet and try again.')
                              : tr('আপলোড হলেই এখানে বিষয় দেখাবে।',
                                  'Subjects will appear here once uploaded.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: kMuted, fontSize: 13)),
                      if (_listFailed) ...<Widget>[
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: _refreshUploaded,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(tr('আবার চেষ্টা করো', 'Try again')),
                        ),
                      ],
                    ],
                  ),
                )
              else ...<Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final int c in visibleClasses)
                      ChoiceChip(
                        label: Text(classLabel(c)),
                        selected: _classNo == c,
                        selectedColor: _accent,
                        labelStyle: TextStyle(
                            color: _classNo == c ? kOnPrimary : kInk,
                            fontWeight: FontWeight.w800),
                        side: BorderSide(color: kBorder),
                        backgroundColor: kSurface,
                        onSelected: (_) => setState(() {
                          _classNo = c;
                          if (c != 13) _shortcutMode = false;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final String sub in subjects) _subjectCard(sub),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// একটা অধ্যায়: নাম + শুধু ওই অধ্যায়ের সূত্র (pack-এর ক্রমেই)।
class _FormulaChapter {
  const _FormulaChapter(this.name, this.formulas);
  final String name;
  final List<Map<dynamic, dynamic>> formulas;
}

/// pack JSON → অধ্যায়ের তালিকা। স্বাভাবিক format chapters[]; pack-এ
/// chapters না থাকলে flat formulas[]-কে প্রতিটা সূত্রের chapter
/// অনুযায়ী ভাগ করা হয়, chapter-ও না থাকলে একটাই “সব সূত্র”
/// অধ্যায় — যাতে যেকোনো পুরনো pack-ও ভেঙে না পড়ে।
final Map<int, List<_FormulaChapter>> _formulaCache =
    <int, List<_FormulaChapter>>{};

List<_FormulaChapter> _formulaChapters(String json,
    {bool shortcutMode = false}) {
  final int key = Object.hash(json.length, json.hashCode, shortcutMode);
  final List<_FormulaChapter>? hit = _formulaCache[key];
  if (hit != null) return hit;
  final List<_FormulaChapter> out =
      _parseFormulaChapters(json, shortcutMode: shortcutMode);
  if (_formulaCache.length > 8) _formulaCache.clear();
  _formulaCache[key] = out;
  return out;
}

List<_FormulaChapter> _parseFormulaChapters(String json,
    {bool shortcutMode = false}) {
  dynamic decoded;
  try {
    decoded = jsonDecode(json);
  } catch (_) {
    return const <_FormulaChapter>[];
  }
  List<Map<dynamic, dynamic>> asFormulas(dynamic raw) =>
      (raw as List<dynamic>? ?? <dynamic>[])
          .whereType<Map<dynamic, dynamic>>()
          .where(
              (Map<dynamic, dynamic> f) => isShortcutEntry(f) == shortcutMode)
          .toList();

  if (decoded is Map && decoded['chapters'] is List) {
    final List<_FormulaChapter> out = <_FormulaChapter>[];
    for (final dynamic ch in decoded['chapters'] as List<dynamic>) {
      if (ch is! Map) continue;
      final List<Map<dynamic, dynamic>> formulas = asFormulas(ch['formulas']);
      if (formulas.isEmpty) continue;
      String name =
          '${ch['chapter'] ?? ch['name'] ?? ch['title'] ?? ''}'.trim();
      if (name.isEmpty) name = tr('সাধারণ সূত্র', 'General formulas');
      out.add(_FormulaChapter(name, formulas));
    }
    if (out.isNotEmpty) return _sortFormulaChapters(out);
  }

  final List<Map<dynamic, dynamic>> flat = decoded is Map
      ? asFormulas(decoded['formulas'])
      : decoded is List
          ? asFormulas(decoded)
          : const <Map<dynamic, dynamic>>[];
  if (flat.isEmpty) return const <_FormulaChapter>[];
  final Map<String, List<Map<dynamic, dynamic>>> grouped =
      <String, List<Map<dynamic, dynamic>>>{};
  for (final Map<dynamic, dynamic> f in flat) {
    String name = '${f['chapter'] ?? ''}'.trim();
    if (name.isEmpty) name = tr('সব সূত্র', 'All formulas');
    grouped.putIfAbsent(name, () => <Map<dynamic, dynamic>>[]).add(f);
  }
  return _sortFormulaChapters(grouped.entries
      .map((MapEntry<String, List<Map<dynamic, dynamic>>> e) =>
          _FormulaChapter(e.key, e.value))
      .toList());
}

/// সূত্রের অধ্যায় স্বাভাবিক ক্রমে (pack-এ যে ক্রমেই থাকুক):
/// অধ্যায় ১, ২, …, ১০। সমান হলে pack-এর ক্রমই থাকে।
List<_FormulaChapter> _sortFormulaChapters(List<_FormulaChapter> chapters) {
  final List<int> order = List<int>.generate(chapters.length, (int i) => i);
  order.sort((int x, int y) {
    final int c = compareChapterNames(chapters[x].name, chapters[y].name);
    return c != 0 ? c : x.compareTo(y);
  });
  return <_FormulaChapter>[for (final int i in order) chapters[i]];
}

/// বিষয়ে ঢুকলে প্রথমে শুধু অধ্যায়গুলো — একটার নিচে আরেকটা
/// (বড় screen/web-এ দুই column)। অধ্যায়ে চাপ দিলে শুধু ওই
/// অধ্যায়ের সূত্র খুলবে; back দিলে আবার এই অধ্যায়ের তালিকায়,
/// আবার back দিলে বিষয়ের তালিকায় ফেরত (Navigator push, তাই
/// ফোনের back button-ও ধাপে ধাপে কাজ করে)।
/// Subject-wise সূত্র PDF বাটন (akter, ২০২৬-১২-২৫):
/// ওই বিষয়ের সব অধ্যায়ের সব সূত্র এক PDF-এ। Pack আগেই
/// load করা আছে বলে নতুন download নেই — tap-এই PDF বনে।
class FormulaNotePdfButton extends StatefulWidget {
  const FormulaNotePdfButton({
    super.key,
    required this.classNo,
    required this.subject,
    required this.chapters,
    this.shortcutMode = false,
  });
  final int classNo;
  final String subject;
  final List<_FormulaChapter> chapters;
  final bool shortcutMode;
  @override
  State<FormulaNotePdfButton> createState() => _FormulaNotePdfButtonState();
}

class _FormulaNotePdfButtonState extends State<FormulaNotePdfButton> {
  bool _busy = false;

  Future<void> _download() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final String cls = classLabel(widget.classNo);
      pushNotePdf(
        context,
        title: widget.shortcutMode
            ? tr('$cls · ${widget.subject} · শর্টকাট/ট্রিকস',
                '$cls · ${widget.subject} · Shortcuts')
            : tr('$cls · ${widget.subject} · সব সূত্র',
                '$cls · ${widget.subject} · All Formulas'),
        subtitle: tr('সব অধ্যায়ের সূত্র একসঙ্গে · Examelia',
            'All chapters together · Examelia'),
        filename:
            'Examelia-Formulas-Class-${normalizeClassNo(widget.classNo)}-${storageSlugForSubject(formulaSubjectFor(widget.classNo, widget.subject))}.pdf',
        items: formulaNoteItems(<(String, List<Map<dynamic, dynamic>>)>[
          for (final _FormulaChapter ch in widget.chapters)
            (ch.name, ch.formulas),
        ]),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('PDF বানানো যায়নি — আবার চেষ্টা করো',
                'Could not make the PDF — please try again'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: _busy ? null : _download,
      icon: _busy
          ? const SizedBox(
              width: 18, height: 18, child: CircularProgressIndicator())
          : const Icon(Icons.picture_as_pdf_outlined),
      label: Text(widget.shortcutMode
          ? tr('সব শর্টকাট PDF download করো', 'Download all shortcuts PDF')
          : tr('সব সূত্র PDF download করো', 'Download all formulas PDF')),
    );
  }
}

class FormulaPackScreen extends StatelessWidget {
  const FormulaPackScreen(
      {super.key,
      required this.classNo,
      required this.subject,
      required this.json,
      this.shortcutMode = false});
  final int classNo;
  final String subject;
  final String json;
  final bool shortcutMode;

  Widget _chapterRow(
      BuildContext context, int index, _FormulaChapter ch, Color color) {
    final Color deep = Color.lerp(color, Colors.black, 0.25)!;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => FormulaChapterScreen(
                classNo: classNo,
                subject: subject,
                chapter: ch.name,
                chapterIndex: index,
                formulas: ch.formulas,
                shortcutMode: shortcutMode,
              ))),
      child: Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kBorder),
          boxShadow: <BoxShadow>[
            BoxShadow(
                color: color.withValues(alpha: 0.14),
                blurRadius: 10,
                offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          children: <Widget>[
            // অধ্যায়ের ক্রমিক নম্বর — শান্ত রঙের ব্যাজ।
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color.lerp(color, Colors.white, 0.22)!,
                    color,
                    deep,
                  ],
                  stops: const <double>[0, 0.55, 1],
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3)),
                ],
              ),
              child: Center(
                child: Text(numStr(index + 1),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900)),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(ch.name,
                      style: TextStyle(
                          color: kInk,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          height: 1.3)),
                  const SizedBox(height: 4),
                  Text(
                      shortcutMode
                          ? tr('${numStr(ch.formulas.length)}টি শর্টকাট',
                              '${ch.formulas.length} shortcuts')
                          : tr('${numStr(ch.formulas.length)}টি সূত্র',
                              '${ch.formulas.length} formulas'),
                      style: TextStyle(
                          color: kMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: kSoft, shape: BoxShape.circle),
              child: Icon(Icons.chevron_right, color: deep, size: 21),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<_FormulaChapter> chapters =
        _formulaChapters(json, shortcutMode: shortcutMode);
    final int total = chapters.fold<int>(
        0, (int a, _FormulaChapter ch) => a + ch.formulas.length);
    final Color color = subjectIcon(subject).$2;
    final Color deep = Color.lerp(color, Colors.black, 0.25)!;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
          leading: exameliaBackButton(context),
          title: Text('${classLabel(classNo)} · ${subjectLabel(subject)}'),
          actions: <Widget>[fontSizeTopButton()]),
      body: chapters.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.functions,
                      size: 52, color: kMuted.withValues(alpha: 0.6)),
                  const SizedBox(height: 10),
                  Text(
                      shortcutMode
                          ? tr('এখনো শর্টকাট/ট্রিকস যোগ হয়নি',
                              'No shortcuts/tricks yet')
                          : tr('সূত্র পাওয়া যায়নি', 'No formulas'),
                      style: TextStyle(
                          color: kInk,
                          fontSize: 16,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                    // মোবাইলে এক column-এ নিচে নিচে; বড়
                    // screen/web-এ দুই column।
                    final bool wide = box.maxWidth >= 720;
                    final double rowWidth =
                        wide ? (box.maxWidth - 28 - 12) / 2 : box.maxWidth - 28;
                    final int perRow = wide ? 2 : 1;
                    final int rowCount =
                        (chapters.length + perRow - 1) ~/ perRow;
                    // Lazy: সব অধ্যায়ের card একসঙ্গে নয়;
                    // wide-এ জোড়া row করে একই ২-column look।
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
                      itemCount: rowCount + 1,
                      itemBuilder: (BuildContext context, int rawI) {
                        if (rawI > 0) {
                          final int start = (rawI - 1) * perRow;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                for (int k = 0; k < perRow; k++) ...<Widget>[
                                  if (k > 0) const SizedBox(width: 12),
                                  SizedBox(
                                    width: rowWidth,
                                    child: start + k < chapters.length
                                        ? RepaintBoundary(
                                            child: _chapterRow(
                                                context,
                                                start + k,
                                                chapters[start + k],
                                                color))
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                    color: color.withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                children: <Widget>[
                                  subjectTile(subject, size: 36),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(subject,
                                            style: TextStyle(
                                                color: kInk,
                                                fontSize: 19,
                                                fontWeight: FontWeight.w900,
                                                height: 1.25)),
                                        const SizedBox(height: 3),
                                        Text(
                                            shortcutMode
                                                ? tr(
                                                    '${classLabel(classNo)} · ${numStr(chapters.length)}টি অধ্যায় · ${numStr(total)}টি শর্টকাট',
                                                    '${classLabel(classNo)} · ${chapters.length} chapters · $total shortcuts')
                                                : tr(
                                                    '${classLabel(classNo)} · ${numStr(chapters.length)}টি অধ্যায় · ${numStr(total)}টি সূত্র',
                                                    '${classLabel(classNo)} · ${chapters.length} chapters · $total formulas'),
                                            style: TextStyle(
                                                color: deep,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800)),
                                        const SizedBox(height: 3),
                                        Text(
                                            shortcutMode
                                                ? tr(
                                                    'অধ্যায়ে চাপ দিলে শুধু ওই অধ্যায়ের শর্টকাট দেখাবে।',
                                                    'Tap a chapter to see only its shortcuts.')
                                                : tr(
                                                    'অধ্যায়ে চাপ দিলে শুধু ওই অধ্যায়ের সূত্র দেখাবে।',
                                                    'Tap a chapter to see only its formulas.'),
                                            style: TextStyle(
                                                color: kMuted,
                                                fontSize: 12.5,
                                                height: 1.35)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            FormulaNotePdfButton(
                              classNo: classNo,
                              subject: subject,
                              chapters: chapters,
                              shortcutMode: shortcutMode,
                            ),
                            const SizedBox(height: 14),
                            if (isChemistrySubject(subject)) ...<Widget>[
                              const PeriodicTableCard(),
                              const SizedBox(height: 14),
                            ],
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
    );
  }
}

/// একটা অধ্যায়ের সূত্র — শুধু এই অধ্যায়েরগুলোই। Back দিলে
/// অধ্যায়ের তালিকায় ফেরত যাবে।
class FormulaChapterScreen extends StatefulWidget {
  const FormulaChapterScreen({
    super.key,
    required this.classNo,
    required this.subject,
    required this.chapter,
    required this.chapterIndex,
    required this.formulas,
    this.shortcutMode = false,
  });
  final int classNo;
  final String subject;
  final String chapter;
  final int chapterIndex;
  final List<Map<dynamic, dynamic>> formulas;
  final bool shortcutMode;
  @override
  State<FormulaChapterScreen> createState() => _FormulaChapterScreenState();
}

class _FormulaChapterScreenState extends State<FormulaChapterScreen> {
  int _showCount = 20;
  bool _downloaded = false;
  bool _downloading = false;
  String _subChapter = '';
  // উপ-অধ্যায় chip/filter হিসাব প্রতি rebuild-এ নয় — একবার
  // হিসাব করে cache (scroll/theme বদলে আবার scan নয়)।
  List<String>? _subOptionsCache;
  List<Map<dynamic, dynamic>>? _filteredCache;
  String _filteredCacheKey = '\u0000';

  String get _chapterKey =>
      formulaChapterKey(widget.classNo, widget.subject, widget.chapter);

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((SharedPreferences prefs) {
      if (mounted && prefs.containsKey(_chapterKey)) {
        setState(() => _downloaded = true);
      }
    });
  }

  /// অধ্যায় download (akter, ২০২৬-১২-২২): প্রশ্নের অধ্যায়ের
  /// মতোই ভিতরে ওপরে বাটন, percent দেখিয়ে নামবে, তারপর
  /// offline-এও এই অধ্যায় চলবে। Browsing-এ download জোর নয়।
  Future<void> _downloadChapter() async {
    if (_downloading || _downloaded) return;
    setState(() => _downloading = true);
    try {
      final String? json = await showFilePackDownloading<String?>(
        context,
        widget.chapter,
        (PackDownloadProgress onProgress) => downloadFormulaPack(
            widget.classNo, widget.subject,
            onProgress: onProgress),
      );
      if (json == null || json.isEmpty) throw Exception('empty');
      final List<_FormulaChapter> chapters =
          _formulaChapters(json, shortcutMode: widget.shortcutMode);
      _FormulaChapter? mine;
      for (final _FormulaChapter ch in chapters) {
        if (ch.name == widget.chapter) mine = ch;
      }
      final List<Map<dynamic, dynamic>> formulas =
          mine?.formulas ?? widget.formulas;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool saved = await prefs.setString(
        _chapterKey,
        jsonEncode(<String, dynamic>{
          'classNo': widget.classNo,
          'subject': widget.subject,
          'chapters': <Map<String, dynamic>>[
            <String, dynamic>{
              'chapter': widget.chapter,
              'formulas': formulas
                  .map(
                      (Map<dynamic, dynamic> f) => Map<String, dynamic>.from(f))
                  .toList(),
            },
          ],
        }),
      );
      if (!saved) throw Exception('save failed');
      if (mounted) {
        setState(() => _downloaded = true);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('অধ্যায় download হয়েছে — offline-এও চলবে',
                'Chapter downloaded — works offline'))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('Download হয়নি — ইন্টারনেট দেখে আবার চেষ্টা করো',
                'Download failed — check internet and retry'))));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final int classNo = widget.classNo;
    final String subject = widget.subject;
    final String chapter = widget.chapter;
    final int chapterIndex = widget.chapterIndex;
    final List<Map<dynamic, dynamic>> allFormulas = widget.formulas;
    // উপ-অধ্যায়: শুধু গণিত/উচ্চতর গণিতে, সূত্রের tag বা
    // taxonomy থাকলেই chip; নাহলে আগের মতোই সব সূত্র।
    final List<String> subOptions = _subOptionsCache ??= subChapterScope(
            classNo, subject)
        ? mergeSubChapterOptions(
            taxonomySubChapters(classNo, subject, chapter),
            allFormulas.map((Map<dynamic, dynamic> f) =>
                normalizeSubChapter(f['subChapter'] ?? f['sub_chapter'] ?? '')))
        : const <String>[];
    if (_filteredCache == null || _filteredCacheKey != _subChapter) {
      _filteredCacheKey = _subChapter;
      _filteredCache = _subChapter.isEmpty
          ? allFormulas
          : allFormulas
              .where((Map<dynamic, dynamic> f) => subChapterMatches(
                  '${f['subChapter'] ?? f['sub_chapter'] ?? ''}', _subChapter))
              .toList();
    }
    final List<Map<dynamic, dynamic>> formulas = _filteredCache!;
    final int shownCount =
        _showCount < formulas.length ? _showCount : formulas.length;
    final Color color = subjectIcon(subject).$2;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        leading: exameliaBackButton(context),
        title: Text(chapter),
        actions: <Widget>[
          authorEditToggleButton(context),
          themeModeTopButton(),
          fontSizeTopButton(),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          // Lazy builder: আগে ListView(children) দিয়ে ৩০টা
          // বড় MathText card একবারে তৈরি হতো — অধ্যায়ে
          // ঢুকলেই আটকাত। এখন শুধু পর্দায় দেখা card-ই
          // তৈরি হয়, scroll-এ পরেরগুলো আসে।
          child: ListView.builder(
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
            itemCount: 1 + shownCount + (_showCount < formulas.length ? 1 : 0),
            itemBuilder: (BuildContext context, int i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: color.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: <Widget>[
                          subjectTile(subject, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                    tr('অধ্যায় ${numStr(chapterIndex + 1)} · $chapter',
                                        'Chapter ${chapterIndex + 1} · $chapter'),
                                    style: TextStyle(
                                        color: kInk,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                        height: 1.3)),
                                const SizedBox(height: 2),
                                Text(
                                    widget.shortcutMode
                                        ? tr(
                                            '${classLabel(classNo)} · ${subjectLabel(subject)} · ${numStr(allFormulas.length)}টি শর্টকাট',
                                            '${classLabel(classNo)} · ${subjectLabel(subject)} · ${allFormulas.length} shortcuts')
                                        : tr(
                                            '${classLabel(classNo)} · ${subjectLabel(subject)} · ${numStr(allFormulas.length)}টি সূত্র',
                                            '${classLabel(classNo)} · ${subjectLabel(subject)} · ${allFormulas.length} formulas'),
                                    style: TextStyle(
                                        color: kMuted,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // অধ্যায় download বাটন — তালিকার ওপরে, প্রশ্নের
                    // অধ্যায়ের মতোই। চাইলে download, না চাইলে নয়।
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _downloaded
                          ? Chip(
                              avatar: Icon(Icons.offline_pin,
                                  size: 18, color: kGood),
                              label: Text(tr('Download করা ✓', 'Downloaded ✓')),
                            )
                          : FilledButton.icon(
                              onPressed: _downloading ? null : _downloadChapter,
                              icon: const Icon(Icons.download, size: 18),
                              label: Text(
                                  tr('অধ্যায় download', 'Download chapter')),
                            ),
                    ),
                    if (subOptions.isNotEmpty)
                      SubChapterChips(
                        options: subOptions,
                        selected: _subChapter,
                        onSelected: (String v) => setState(() {
                          _subChapter = v;
                          _showCount = 20;
                        }),
                      ),
                    const SizedBox(height: 14),
                    if (formulas.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 30),
                        child: Text(
                            widget.shortcutMode
                                ? tr('এখনো শর্টকাট/ট্রিকস যোগ হয়নি',
                                    'No shortcuts/tricks yet')
                                : tr('সূত্র পাওয়া যায়নি', 'No formulas'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: kInk,
                                fontSize: 16,
                                fontWeight: FontWeight.w800)),
                      ),
                  ],
                );
              }
              final int fi = i - 1;
              if (fi < shownCount) {
                // RepaintBoundary: scroll-এর সময় প্রতিটা card
                // আলাদা layer-এ paint হয় — web-এ পুরো screen
                // বারবার repaint হয়ে কালো ঝলক (flicker) কমে
                // (akter, ২০২৬-১২-২৩)।
                return RepaintBoundary(
                  child: _formulaCard(context, formulas[fi],
                      classNo: classNo,
                      subject: subject,
                      chapter: chapter,
                      index: fi),
                );
              }
              return OutlinedButton(
                onPressed: () => setState(() => _showCount += 20),
                child: Text(tr(
                    'আরো সূত্র দেখাও (${numStr(formulas.length - _showCount)}টি বাকি)',
                    'Show more formulas (${formulas.length - _showCount} left)')),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// একটা সূত্রের কার্ড (akter-এর ছবি অনুযায়ী, ২০২৬-১২-২৪):
/// পুরো কার্ডটাই হালকা pastel রঙের, একটার পর একটা রঙ বদলায়
/// (ধূসর → হালকা আকাশি → হালকা হলুদ → হালকা সবুজ → হালকা
/// গোলাপি → হালকা কমলা)। ওপরে মাঝখানে অনেক বড় সূত্র, নিচে
/// প্রতিটা চিহ্নের অর্থ আলাদা লাইনে মাঝখানে। ভেতরে আলাদা
/// বাক্স/strip/chip নেই — আগের format বাদ।
Widget _formulaCard(BuildContext context, Map<dynamic, dynamic> f,
    {required int classNo,
    required String subject,
    required String chapter,
    required int index}) {
  final String title = '${f['title'] ?? ''}'.trim();
  final List<dynamic> symbols = (f['symbols'] as List<dynamic>? ?? <dynamic>[]);
  // ছবির pastel রঙগুলো; Dark/AMOLED-এ একই রঙের গাঢ় রূপ,
  // যাতে চোখে না লাগে আর লেখা পড়া যায়।
  const List<Color> pastelLight = <Color>[
    Color(0xFFE9E7E4), // হালকা ধূসর
    Color(0xFFD8F4F8), // হালকা আকাশি
    Color(0xFFFFF6C4), // হালকা হলুদ
    Color(0xFFDFF3DC), // হালকা সবুজ
    Color(0xFFFBE3E8), // হালকা গোলাপি
    Color(0xFFFFE9D2), // হালকা কমলা
  ];
  const List<Color> pastelDark = <Color>[
    Color(0xFF2A2E2C),
    Color(0xFF17333B),
    Color(0xFF38331A),
    Color(0xFF1E3524),
    Color(0xFF3A242C),
    Color(0xFF3A2C1C),
  ];
  final Color cardColor =
      (kDarkMode ? pastelDark : pastelLight)[index % pastelLight.length];
  return Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 26),
    decoration: BoxDecoration(
      color: cardColor,
      borderRadius: BorderRadius.circular(28),
      boxShadow: <BoxShadow>[
        BoxShadow(
            color: const Color(0x1F000000),
            blurRadius: 10,
            offset: const Offset(0, 4)),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        // ওপরে বাম কোণে কার্ডের নম্বর (১, ২, ৩…); নাম থাকলে
        // মাঝখানেই থাকে, ডানদিকে সমান ফাঁকা জায়গা।
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: kInk.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Text(numStr(index + 1),
                  style: TextStyle(
                      color: kMuted,
                      fontSize: 14,
                      fontWeight: FontWeight.w900)),
            ),
            Expanded(
              child: title.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: kMuted,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              height: 1.3)),
                    ),
            ),
            const SizedBox(width: 30),
          ],
        ),
        const SizedBox(height: 12),
        // Edit pencil শুধু top bar-এর pencil toggle চালু
        // থাকলে (Practice/Make-এর মতোই); default লুকানো।
        ValueListenableBuilder<bool>(
          valueListenable: authorEditMode,
          builder: (BuildContext context, bool on, Widget? child) =>
              on && AuthController.instance.isAuthor
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _editFormula(context, f,
                            classNo: classNo,
                            subject: subject,
                            chapter: chapter,
                            index: index),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: Text(tr('পরিচালনা: edit', 'Management: edit')),
                      ),
                    )
                  : const SizedBox.shrink(),
        ),
        // সূত্র: অনেক বড়, মাঝখানে, কার্ডের ওপরের দিকে —
        // ছবির মতোই, আলাদা বাক্স ছাড়া।
        FittedBox(
          fit: BoxFit.scaleDown,
          child: MathText('${f['formula'] ?? ''}',
              formula: true,
              style: TextStyle(
                  color: kInk,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  height: 1.25)),
        ),
        if (symbols.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          // অর্থ: প্রতিটা চিহ্ন আলাদা লাইনে, মাঝখানে,
          // সূত্রের প্রায় অর্ধেক font-এ (36-এর অর্ধেক 18)।
          for (final dynamic sym in symbols)
            if (sym is Map)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '${sym['symbol'] ?? ''}',
                        style: TextStyle(
                            color: kInk,
                            fontSize: 18,
                            fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: ' = ${sym['meaning'] ?? ''}',
                        style: TextStyle(
                            color: kInk,
                            fontSize: 18,
                            fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
        ],
        // শর্টকাটের note/example থাকলে কার্ডের নিচে।
        if ('${f['note'] ?? ''}'.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Text('${f['note']}'.trim(),
              textAlign: TextAlign.center,
              style: TextStyle(color: kMuted, fontSize: 15, height: 1.45)),
        ],
        if ('${f['example'] ?? ''}'.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
              tr('উদাহরণ: ${'${f['example']}'.trim()}',
                  'Example: ${'${f['example']}'.trim()}'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.45)),
        ],
      ],
    ),
  );
}

/// পরিচালনা থেকে সূত্র edit: নাম/সূত্র/পরিচয় বদলে confirm করলে
/// পুরো pack file storage-এ আবার ওঠে, ফোনের cache-ও বদলে যায়।
Future<void> _editFormula(
  BuildContext context,
  Map<dynamic, dynamic> f, {
  required int classNo,
  required String subject,
  required String chapter,
  required int index,
}) async {
  final TextEditingController title =
      TextEditingController(text: '${f['title'] ?? ''}');
  final TextEditingController formula =
      TextEditingController(text: '${f['formula'] ?? ''}');
  final List<dynamic> symbols = (f['symbols'] as List<dynamic>? ?? <dynamic>[]);
  final TextEditingController symbolText = TextEditingController(
    text: symbols
        .whereType<Map>()
        .map((Map e) => '${e['symbol'] ?? ''} = ${e['meaning'] ?? ''}')
        .join('\n'),
  );
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext c) => AlertDialog(
      title: Text(tr('সূত্র edit করো', 'Edit formula')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
                controller: title,
                decoration: InputDecoration(labelText: tr('নাম', 'Title'))),
            TextField(
                controller: formula,
                decoration: InputDecoration(labelText: tr('সূত্র', 'Formula'))),
            TextField(
              controller: symbolText,
              maxLines: 6,
              decoration: InputDecoration(
                  labelText: tr('পরিচয় (প্রতি লাইনে: v = শেষ বেগ)',
                      'Symbols (one per line: v = final velocity)')),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text(tr('না', 'No'))),
        ElevatedButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text(tr('Publish confirm', 'Confirm publish'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String key = 'formula_pack_${classNo}_$subject';
    final String? raw = prefs.getString(key);
    if (raw == null) throw StateError(tr('pack cache নেই', 'No cached pack'));
    final Map<String, dynamic> pack =
        Map<String, dynamic>.from(jsonDecode(raw) as Map);
    bool done = false;
    for (final dynamic ch
        in (pack['chapters'] as List<dynamic>? ?? <dynamic>[])) {
      if (ch is! Map || ch['chapter'] != chapter) continue;
      final List<dynamic> list = ch['formulas'] as List<dynamic>;
      if (index < 0 || index >= list.length) continue;
      list[index] = <String, dynamic>{
        'title': title.text.trim(),
        'formula': formula.text.trim(),
        'symbols': symbolText.text
            .split('\n')
            .map((String line) => line.trim())
            .where((String line) => line.contains('='))
            .map((String line) {
          final int at = line.indexOf('=');
          return <String, dynamic>{
            'symbol': line.substring(0, at).trim(),
            'meaning': line.substring(at + 1).trim(),
          };
        }).toList(),
      };
      done = true;
    }
    if (!done)
      throw StateError(tr('সূত্র খুঁজে পাওয়া যায়নি', 'Formulas not found'));
    pack['version'] = ((pack['version'] as num?)?.toInt() ?? 1) + 1;
    await AuthController.instance.authorSaveFormulaPack(classNo, subject, pack);
    await prefs.setString(key, jsonEncode(pack));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('সূত্র সেভ হয়েছে ✓ আবার ঢুকলে নতুনটা দেখাবে',
              'Formula saved ✓ reopen to see it'))));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
    }
  }
}
