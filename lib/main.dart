import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:permission_handler/permission_handler.dart';
import 'engine.dart';

const red = Color(0xFFFF3F3F);
const docs = '/storage/emulated/0/Documents/Rigid';

void main() => runApp(MaterialApp(
    title: 'Rigid',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: const ColorScheme.dark(primary: red, surface: Colors.black)),
    home: const Home()));

Future<String?> ask(BuildContext c, String title, [String init = '']) {
  var v = init;
  return showDialog<String>(context: c, builder: (c) => AlertDialog(
    title: Text(title),
    content: TextFormField(initialValue: init, autofocus: true, onChanged: (s) => v = s),
    actions: [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
      FilledButton(onPressed: () => Navigator.pop(c, v.trim()), child: const Text('OK')),
    ]));
}

void say(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
String base(String p) => p.split('/').last;

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  String root = docs;
  List<Directory> projects = [];
  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    if (!await Permission.manageExternalStorage.request().isGranted) {
      await Permission.storage.request();
    }
    try {
      Directory(root).createSync(recursive: true);
      projects = Directory(root).listSync().whereType<Directory>()
          .where((d) => File('${d.path}/project.json').existsSync()).toList();
    } catch (_) {
      if (mounted) say(context, 'Folder tidak bisa dibuka. Izinkan akses file di Pengaturan.');
    }
    if (mounted) setState(() {});
  }

  Future<void> create() async {
    final name = await ask(context, 'Nama project');
    if (name == null || name.isEmpty || name.contains('/') || name.startsWith('.')) return;
    try {
      final f = File('$root/$name/project.json');
      if (!f.existsSync()) {
        f.createSync(recursive: true);
        f.writeAsStringSync('{"nodes":[]}');
      }
    } catch (e) {
      if (mounted) say(context, 'Gagal membuat project: $e');
    }
    await load();
  }

  Future<void> install() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    if (r == null) return;
    try {
      final z = ZipDecoder().decodeBytes(File(r.files.single.path!).readAsBytesSync());
      final j = z.files.firstWhere((f) => f.isFile && base(f.name) == 'project.json');
      final prefix = j.name.substring(0, j.name.length - 'project.json'.length);
      var dir = '$root/${base(r.files.single.path!).replaceAll('.zip', '')}';
      while (Directory(dir).existsSync()) { dir = '${dir}_baru'; }
      for (final f in z.files) {
        // tolak path berbahaya (zip slip)
        if (!f.isFile || !f.name.startsWith(prefix) || f.name.split('/').contains('..')) continue;
        File('$dir/${f.name.substring(prefix.length)}')
          ..createSync(recursive: true)
          ..writeAsBytesSync(f.content as List<int>);
      }
    } catch (_) {
      if (mounted) say(context, 'Zip gagal dipasang. Pastikan berisi project.json.');
    }
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rigid'), actions: [
      IconButton(tooltip: 'Ganti folder', icon: const Icon(Icons.folder_open), onPressed: () async {
        final p = await FilePicker.platform.getDirectoryPath();
        if (p != null) { root = p; load(); }
      }),
      IconButton(tooltip: 'Pasang project zip', icon: const Icon(Icons.archive), onPressed: install),
    ]),
    floatingActionButton: FloatingActionButton.extended(onPressed: create, label: const Text('Project baru'), icon: const Icon(Icons.add)),
    body: ListView(children: [
      Padding(padding: const EdgeInsets.all(16), child: Text(root)),
      for (final d in projects)
        ListTile(leading: const Icon(Icons.sports_esports, color: red), title: Text(base(d.path)),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Editor(d.path)))),
    ]));
}

class Editor extends StatefulWidget {
  final String dir;
  const Editor(this.dir, {super.key});
  @override
  State<Editor> createState() => _Editor();
}

class _Editor extends State<Editor> {
  late final Map data = jsonDecode(File('${widget.dir}/project.json').readAsStringSync());
  List get nodes => data['nodes'];
  Map? sel;
  final images = <String, ui.Image>{};
  @override
  void initState() { super.initState(); loadImages(); }

  List<File> get assets {
    final d = Directory('${widget.dir}/assets');
    return d.existsSync() ? d.listSync(recursive: true).whereType<File>().toList() : [];
  }
  String rel(File f) => f.path.substring(widget.dir.length + 1);

  Future<void> loadImages() async {
    for (final f in assets) {
      try {
        images[rel(f)] = await decodeImageFromList(f.readAsBytesSync());
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  void change([VoidCallback? f]) {
    setState(() => f?.call());
    File('${widget.dir}/project.json').writeAsStringSync(jsonEncode(data));
  }

  void copy(String from, String to) => File('${widget.dir}/assets/$to')
    ..createSync(recursive: true)
    ..writeAsBytesSync(File(from).readAsBytesSync());

  Future<void> importFiles(bool folder) async {
    try {
      if (folder) {
        final p = await FilePicker.platform.getDirectoryPath();
        if (p == null) return;
        final list = Directory(p).listSync(recursive: true).whereType<File>().toList();
        for (final f in list) {
          copy(f.path, '${base(p)}/${f.path.substring(p.length + 1)}');
        }
      } else {
        final r = await FilePicker.platform.pickFiles(allowMultiple: true);
        for (final f in r?.files ?? <PlatformFile>[]) {
          copy(f.path!, f.name);
        }
      }
    } catch (e) {
      if (mounted) say(context, 'Impor gagal: $e');
    }
    await loadImages();
  }

  void addNode() => change(() {
    sel = {'name': 'Node${nodes.length + 1}', 'img': '', 'x': 288, 'y': 148, 'w': 64, 'h': 64, 'frames': 1, 'fps': 8, 'blocks': []};
    nodes.add(sel);
  });

  Widget number(String label, Map m, String k) => Padding(
    padding: const EdgeInsets.all(4),
    child: SizedBox(width: 90, child: TextFormField(
      key: ValueKey('${identityHashCode(m)}$k${m[k]}'),
      initialValue: '${m[k]}',
      keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (s) { final v = num.tryParse(s); if (v != null) { m[k] = v; File('${widget.dir}/project.json').writeAsStringSync(jsonEncode(data)); } },
      onTapOutside: (_) { FocusManager.instance.primaryFocus?.unfocus(); setState(() {}); })));

  // LineRigid: area tempat blok dijatuhkan
  Widget script(List list) => DragTarget<String>(
    onAcceptWithDetails: (d) => change(() => list.add({
      't': d.data, 'v': d.data == 'if' ? 0 : d.data == 'rep' ? 2 : 5,
      if (d.data == 'if') 'c': 'sentuh',
      if (d.data == 'if' || d.data == 'rep') 'b': []})),
    builder: (_, over, __) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(border: Border.all(color: over.isEmpty ? Colors.white24 : red)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final b in list) Card(
          key: ObjectKey(b),
          color: b['t'] == 'if' || b['t'] == 'rep' ? const Color(0xFF4A1717) : const Color(0xFF26262B),
          child: Padding(padding: const EdgeInsets.all(6), child: Column(children: [
            Row(children: [
              Text(acts[b['t']]!),
              const SizedBox(width: 8),
              if (b['t'] == 'if') Expanded(child: DropdownButton<String>(
                isExpanded: true, value: b['c'],
                items: [for (final e in conds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => change(() => b['c'] = v))) else const Spacer(),
              if (b['t'] != 'hide') number('nilai', b, 'v'),
              IconButton(icon: const Icon(Icons.close), onPressed: () => change(() => list.remove(b))),
            ]),
            if (b['b'] != null) script(b['b']),
          ]))),
        const Padding(padding: EdgeInsets.all(8), child: Text('Seret blok ke sini')),
      ])));

  @override
  Widget build(BuildContext context) => DefaultTabController(length: 4, child: Scaffold(
    appBar: AppBar(title: Text(base(widget.dir)), actions: [
      IconButton(tooltip: 'Jalankan game', icon: const Icon(Icons.play_arrow, color: red), onPressed: () =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => Game(nodes, images)))),
    ]),
    body: Column(children: [
      AspectRatio(aspectRatio: 16 / 9, child: LayoutBuilder(builder: (_, box) => GestureDetector(
        onPanStart: (d) {
          final p = d.localPosition * (640 / box.maxWidth);
          for (final n in nodes.reversed) {
            if (Rect.fromLTWH(n['x'] * 1.0, n['y'] * 1.0, n['w'] * 1.0, n['h'] * 1.0).contains(p)) {
              setState(() => sel = n);
              break;
            }
          }
        },
        onPanUpdate: (d) {
          if (sel == null) return;
          final m = d.delta * (640 / box.maxWidth);
          setState(() { sel!['x'] += m.dx.round(); sel!['y'] += m.dy.round(); });
        },
        onPanEnd: (_) => change(),
        child: CustomPaint(size: Size.infinite, painter: Scene([for (final n in nodes) Actor(n)], images, 0, sel))))),
      const TabBar(tabs: [Tab(text: 'Node'), Tab(text: 'Inspector'), Tab(text: 'LineRigid'), Tab(text: 'File')]),
      Expanded(child: TabBarView(physics: const NeverScrollableScrollPhysics(), children: [
        ListView(children: [
          TextButton.icon(onPressed: addNode, icon: const Icon(Icons.add), label: const Text('Tambah node')),
          for (final n in nodes) ListTile(
            selected: n == sel, title: Text(n['name']), onTap: () => setState(() => sel = n),
            trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () => change(() {
              nodes.remove(n);
              if (sel == n) sel = null;
            }))),
        ]),
        sel == null ? const Center(child: Text('Pilih node dulu')) : ListView(padding: const EdgeInsets.all(12), children: [
          ListTile(title: Text(sel!['name']), trailing: const Icon(Icons.edit), onTap: () async {
            final s = await ask(context, 'Nama node', sel!['name']);
            if (s != null && s.isNotEmpty) change(() => sel!['name'] = s);
          }),
          DropdownButton<String>(isExpanded: true, value: images.containsKey(sel!['img']) ? sel!['img'] : '',
            items: [const DropdownMenuItem(value: '', child: Text('Tanpa gambar')),
              for (final k in images.keys) DropdownMenuItem(value: k, child: Text(k))],
            onChanged: (v) => change(() => sel!['img'] = v)),
          Wrap(children: [
            for (final k in ['x', 'y', 'w', 'h']) number(k.toUpperCase(), sel!, k),
            number('Frame', sel!, 'frames'), number('FPS', sel!, 'fps'),
          ]),
          const Text('Sprite sheet: frame berjajar horizontal.'),
        ]),
        sel == null ? const Center(child: Text('Pilih node dulu')) : Column(children: [
          Wrap(spacing: 6, children: [
            for (final e in acts.entries) Draggable<String>(
              data: e.key,
              feedback: Material(child: Chip(label: Text(e.value))),
              child: Chip(label: Text(e.value))),
          ]),
          Expanded(child: SingleChildScrollView(child: script(sel!['blocks']))),
        ]),
        ListView(children: [
          OverflowBar(children: [
            TextButton(onPressed: () => importFiles(false), child: const Text('Impor file')),
            TextButton(onPressed: () => importFiles(true), child: const Text('Impor folder')),
          ]),
          for (final f in assets) ListTile(title: Text(rel(f)), trailing: IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () { f.deleteSync(); images.remove(rel(f)); change(); })),
        ]),
      ])),
    ])));
}

class Game extends StatefulWidget {
  final List nodes;
  final Map<String, ui.Image> images;
  const Game(this.nodes, this.images, {super.key});
  @override
  State<Game> createState() => _Game();
}

class _Game extends State<Game> with SingleTickerProviderStateMixin {
  late final actors = [for (final n in widget.nodes) Actor(n)];
  late final Ticker ticker;
  double time = 0, acc = 0;
  Duration last = Duration.zero;
  bool touch = false, first = true;
  @override
  void initState() {
    super.initState();
    // logika tetap 60 langkah per detik
    ticker = createTicker((t) {
      acc += ((t - last).inMicroseconds / 1e6).clamp(0, 0.1);
      last = t;
      while (acc >= 1 / 60) {
        for (final a in actors) {
          if (a.alive) runBlocks(a.n['blocks'], a, actors, first, touch);
        }
        first = false;
        acc -= 1 / 60;
        time += 1 / 60;
      }
      setState(() {});
    })..start();
  }
  @override
  void dispose() { ticker.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Game berjalan')),
    body: Listener(
      onPointerDown: (_) => touch = true,
      onPointerUp: (_) => touch = false,
      onPointerCancel: (_) => touch = false,
      child: Container(color: Colors.black, alignment: Alignment.center,
        child: AspectRatio(aspectRatio: 16 / 9,
          child: CustomPaint(size: Size.infinite, painter: Scene(actors, widget.images, time))))));
}
