import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const gold = Color(0xFFB8892D);
const ink = Color(0xFF29251D);
const cream = Color(0xFFFBF7EF);
const apiUrl = String.fromEnvironment('API_URL');

void main() => runApp(const JewelMatchApp());

class JewelMatchApp extends StatelessWidget {
  const JewelMatchApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'JewelMatch',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: cream,
      colorScheme: ColorScheme.fromSeed(seedColor: gold),
      appBarTheme: const AppBarTheme(backgroundColor: cream, foregroundColor: ink),
    ),
    home: const JewelMatchHome(),
  );
}

class JewelMatchHome extends StatefulWidget {
  const JewelMatchHome({super.key});
  @override
  State<JewelMatchHome> createState() => _JewelMatchHomeState();
}

class _JewelMatchHomeState extends State<JewelMatchHome> {
  int tab = 0;
  File? photo;
  bool loading = false;
  String error = '';
  String accountName = '';
  List<Map<String, dynamic>> recommendations = [];
  List<Map<String, dynamic>> wishlist = [];
  List<Map<String, dynamic>> bag = [];
  final picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      wishlist = _decodeList(prefs.getString('wishlist'));
      bag = _decodeList(prefs.getString('bag'));
      accountName = prefs.getString('accountName') ?? '';
    });
  }

  List<Map<String, dynamic>> _decodeList(String? value) {
    if (value == null || value.isEmpty) return [];
    try {
      return (jsonDecode(value) as List).map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) { return []; }
  }

  Future<void> _saveLists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wishlist', jsonEncode(wishlist));
    await prefs.setString('bag', jsonEncode(bag));
  }

  String _key(Map<String, dynamic> item) =>
      '${item['category'] ?? ''}|${item['name'] ?? item['description'] ?? ''}';

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await picker.pickImage(source: source, imageQuality: 82, maxWidth: 1600);
      if (file != null && mounted) setState(() { photo = File(file.path); error = ''; recommendations = []; });
    } catch (e) {
      if (mounted) setState(() => error = 'Could not open image: $e');
    }
  }

  Future<void> _analyse() async {
    if (photo == null || loading) return;
    if (apiUrl.isEmpty) {
      setState(() => error = 'AI backend URL is not configured. Set GitHub Actions variable API_URL to your Netlify function URL.');
      return;
    }
    setState(() { loading = true; error = ''; recommendations = []; });
    try {
      final bytes = await photo!.readAsBytes();
      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'imageBase64': base64Encode(bytes), 'mimeType': 'image/jpeg'}),
      ).timeout(const Duration(seconds: 100));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        String detail = response.body;
        try {
          final decoded = jsonDecode(detail);
          detail = decoded['error']?.toString() ?? decoded['details']?.toString() ?? detail;
        } catch (_) {}
        throw Exception('AI request failed (${response.statusCode}): $detail');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final raw = data['recommendations'];
      if (raw is! List || raw.isEmpty) throw Exception('AI response did not contain recommendations.');
      final items = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (items.length != 10) throw Exception('AI returned ${items.length} recommendations; expected 10.');
      if (!mounted) return;
      setState(() => recommendations = items);
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _toggleWishlist(Map<String, dynamic> item) async {
    final key = _key(item);
    setState(() {
      if (wishlist.any((e) => _key(e) == key)) {
        wishlist.removeWhere((e) => _key(e) == key);
      } else {
        wishlist.add(Map<String, dynamic>.from(item));
      }
    });
    await _saveLists();
  }

  Future<void> _addToBag(Map<String, dynamic> item) async {
    if (!bag.any((e) => _key(e) == _key(item))) {
      setState(() => bag.add(Map<String, dynamic>.from(item)));
      await _saveLists();
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Added to shopping bag')));
  }

  Future<void> _removeBag(Map<String, dynamic> item) async {
    setState(() => bag.removeWhere((e) => _key(e) == _key(item)));
    await _saveLists();
  }

  void _openAccountEditor() {
    final controller = TextEditingController(text: accountName);
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Your name'),
      content: TextField(controller: controller, decoration: const InputDecoration(hintText: 'Enter your name')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('accountName', controller.text.trim());
          if (mounted) setState(() => accountName = controller.text.trim());
          if (ctx.mounted) Navigator.pop(ctx);
        }, child: const Text('Save')),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('JewelMatch', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [
        IconButton(
          tooltip: 'Shopping bag',
          onPressed: () => setState(() => tab = 3),
          icon: Badge(
            isLabelVisible: bag.isNotEmpty,
            label: Text('${bag.length}'),
            child: const Icon(Icons.shopping_bag_outlined),
          ),
        ),
      ],
    ),
    body: IndexedStack(index: tab, children: [
      _homePage(), _wishlistPage(), _accountPage(), _bagPage(),
    ]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
        NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Wishlist'),
        NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
        NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Bag'),
      ],
      onDestinationSelected: (index) => setState(() => tab = index),
    ),
  );

  Widget _homePage() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFF4E5C6), Colors.white]),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE2D4B5)),
        ),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('YOUR OUTFIT. OUR EXPERTISE.', style: TextStyle(color: gold, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          SizedBox(height: 18),
          Text('Find your perfect jewellery match.', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: ink)),
          SizedBox(height: 12),
          Text('Upload your look and discover a coordinated style.', style: TextStyle(color: Colors.black54, fontSize: 16)),
        ]),
      ),
      const SizedBox(height: 24),
      const Text('Start with your outfit', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 14),
      Container(
        height: 250,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFDCCFAF))),
        child: photo == null
          ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.add_photo_alternate_outlined, size: 54, color: gold),
              SizedBox(height: 12),
              Text('Tap to upload outfit photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              SizedBox(height: 8),
              Text('Saree • Lehenga • Suit • Dress', style: TextStyle(color: Colors.grey)),
            ])
          : ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.file(photo!, fit: BoxFit.contain, width: double.infinity, height: 250)),
      ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: loading ? null : () => _pick(ImageSource.camera), icon: const Icon(Icons.camera_alt_outlined), label: const Text('Camera'))),
        const SizedBox(width: 12),
        Expanded(child: FilledButton.tonalIcon(onPressed: loading ? null : () => _pick(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Gallery'))),
      ]),
      const SizedBox(height: 12),
      SizedBox(height: 54, child: FilledButton.icon(
        onPressed: photo == null || loading ? null : _analyse,
        icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
        label: Text(loading ? 'Analysing...' : 'Analyse my outfit'),
      )),
      if (error.isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(error, style: const TextStyle(color: Colors.red),),
      ),
      if (recommendations.isNotEmpty) ...[
        const SizedBox(height: 24),
        const Text('Your 10 jewellery matches', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ...recommendations.map(_recommendationCard),
      ],
      const SizedBox(height: 28),
      const Center(child: Text('JEWELMATCH • STYLE WITH CONFIDENCE', style: TextStyle(color: gold, fontWeight: FontWeight.bold, letterSpacing: 1))),
    ],
  );

  Widget _recommendationCard(Map<String, dynamic> item) {
    final saved = wishlist.any((e) => _key(e) == _key(item));
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(top: 10),
      child: ListTile(
        title: Text(item['category']?.toString() ?? 'Jewellery', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('${item['name'] ?? ''}\n${item['description'] ?? ''}'),
        isThreeLine: true,
        leading: const CircleAvatar(backgroundColor: Color(0xFFF5E8CC), child: Icon(Icons.diamond_outlined, color: gold)),
        trailing: PopupMenuButton<String>(
          onSelected: (v) => v == 'save' ? _toggleWishlist(item) : _addToBag(item),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'save', child: Text(saved ? 'Remove from wishlist' : 'Save to wishlist')),
            const PopupMenuItem(value: 'bag', child: Text('Add to shopping bag')),
          ],
        ),
      ),
    );
  }

  Widget _itemListPage(String title, IconData icon, List<Map<String, dynamic>> items, {bool bagMode = false}) {
    if (items.isEmpty) return _emptyPage(title, icon, bagMode ? 'Your shopping bag is empty.' : 'Your saved jewellery matches will appear here.');
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      const SizedBox(height: 10),
      ...items.map((item) => Card(color: Colors.white, child: ListTile(
        leading: const Icon(Icons.diamond_outlined, color: gold),
        title: Text(item['category']?.toString() ?? 'Jewellery'),
        subtitle: Text('${item['name'] ?? item['description'] ?? ''}'),
        trailing: IconButton(
          tooltip: bagMode ? 'Remove' : 'Remove from wishlist',
          icon: Icon(bagMode ? Icons.delete_outline : Icons.favorite, color: bagMode ? ink : Colors.red),
          onPressed: () => bagMode ? _removeBag(item) : _toggleWishlist(item),
        ),
      ))),
    ]);
  }

  Widget _wishlistPage() => _itemListPage('Wishlist', Icons.favorite_border, wishlist);
  Widget _bagPage() => _itemListPage('Shopping Bag', Icons.shopping_bag_outlined, bag, bagMode: true);

  Widget _accountPage() => Center(child: Padding(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircleAvatar(radius: 38, backgroundColor: Color(0xFFF1E2C2), child: Icon(Icons.person_outline, size: 42, color: gold)),
      const SizedBox(height: 16),
      const Text('My Account', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text(accountName.isEmpty ? 'Welcome to JewelMatch' : 'Hello, $accountName'),
      const SizedBox(height: 16),
      OutlinedButton.icon(onPressed: _openAccountEditor, icon: const Icon(Icons.edit_outlined), label: const Text('Edit profile name')),
    ]),
  ));

  Widget _emptyPage(String title, IconData icon, String message) => Center(child: Padding(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 58, color: gold),
      const SizedBox(height: 16),
      Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      const SizedBox(height: 10),
      Text(message, textAlign: TextAlign.center),
      const SizedBox(height: 18),
      OutlinedButton(onPressed: () => setState(() => tab = 0), child: const Text('Back to Home')),
    ]),
  ));
}
