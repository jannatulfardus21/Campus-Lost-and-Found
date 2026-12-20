import 'dart:typed_data';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

final auth = FirebaseAuth.instance;
final db = FirebaseFirestore.instance;
final items = db.collection('items');
final members = db.collection('users');
final admins = db.collection('admins');
final blocked = db.collection('blockedUsers');
final chats = db.collection('chats');
final userStream = auth.userChanges();

bool diuEmail(String? value) =>
    RegExp(r'^[^@\s]+@diu[.]edu[.]bd$', caseSensitive: false)
        .hasMatch(value?.trim() ?? '');

String cleanPhone(String value) => value.replaceAll(RegExp(r'[\s()-]'), '');
bool validPhone(String value) => RegExp(r'^[+]?[0-9]{7,15}$').hasMatch(cleanPhone(value));
bool verifiedUser(User? u) =>
    u != null && !u.isAnonymous && diuEmail(u.email) && u.emailVerified;

Future<void> openPhone(BuildContext context, String number, String scheme) async {
  try {
    final ok = await launchUrl(Uri(scheme: scheme, path: cleanPhone(number)),
        mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) notify(context, 'No compatible phone app found.');
  } catch (e) {
    if (context.mounted) notify(context, 'Unable to open phone app: $e');
  }
}

Future<bool> confirmAction(BuildContext context, String title, String message) async =>
    await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(title), content: Text(message), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm')),
      ])) ?? false;
const blue = Color(0xFF1565C0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  db.settings = const Settings(persistenceEnabled: false);
  runApp(const CampusApp());
}

void notify(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class CampusApp extends StatelessWidget {
  const CampusApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Campus Lost & Found',
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: blue), scaffoldBackgroundColor: const Color(0xFFF5F7FA), inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder())),
    home: StreamBuilder<User?>(stream: userStream, builder: (context, snapshot) {
      if (snapshot.hasError) return Scaffold(body: Center(child: Text('${snapshot.error}')));
      if (snapshot.connectionState == ConnectionState.waiting) return const Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.manage_search, size: 90, color: blue), Text('Campus Lost & Found'), CircularProgressIndicator()])));
      final u = snapshot.data;
      if (u == null) return const LoginPage();
      if (u.isAnonymous || !diuEmail(u.email)) {
        return const AccessNotice(message: 'Only verified @diu.edu.bd accounts can use this app.');
      }
      if (!u.emailVerified) return VerificationPage(key: ValueKey(u.uid));
      return StudentGate(key: ValueKey(u.uid), uid: u.uid);
    }),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController(), name = TextEditingController();
  bool register = false, busy = false;
  final form = GlobalKey<FormState>();
  @override
  void dispose() { email.dispose(); password.dispose(); name.dispose(); super.dispose(); }
  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final address = email.text.trim().toLowerCase();
    final secret = password.text;
    final studentName = name.text.trim();
    setState(() => busy = true);
    try {
      if (register) {
        final result = await auth.createUserWithEmailAndPassword(email: address, password: secret);
        await result.user?.updateDisplayName(studentName);
        await result.user?.sendEmailVerification();
      } else {
        await auth.signInWithEmailAndPassword(email: address, password: secret);
      }
    } on FirebaseAuthException catch (e) { if (mounted) notify(context, e.message ?? e.code); }
    catch (e) { if (mounted) notify(context, '$e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 450), child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    const Icon(Icons.manage_search, size: 90, color: blue),
    const Text('Campus Lost & Found', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: blue)),
    const SizedBox(height: 8), const Text('Lose Less, Find Faster.', textAlign: TextAlign.center), const SizedBox(height: 30),
    Text(register ? 'Create account' : 'Welcome back', style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 16),
    if (register) ...[TextFormField(controller: name, maxLength: 100, decoration: const InputDecoration(labelText: 'Student name'), validator: (v) => v == null || v.trim().isEmpty ? 'Enter your name' : null), const SizedBox(height: 12)],
    TextFormField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'DIU student email', hintText: 'student@diu.edu.bd'), validator: (v) => !diuEmail(v) ? 'Only @diu.edu.bd email is accepted' : null), const SizedBox(height: 12),
    TextFormField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password'), validator: (v) => v == null || v.length < 6 ? 'Use at least 6 characters' : null), const SizedBox(height: 20),
    FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Please wait...' : register ? 'Register' : 'Login')),
    TextButton(onPressed: busy ? null : () => setState(() => register = !register), child: Text(register ? 'Already registered? Login' : 'New student? Create account')),
    const Text('For verified DIU accounts only', textAlign: TextAlign.center),
    if (!register) TextButton(onPressed: busy ? null : () async { if (!diuEmail(email.text)) { notify(context, 'Enter your DIU email first'); return; } try { await auth.sendPasswordResetEmail(email: email.text.trim().toLowerCase()); if (context.mounted) notify(context, 'Password reset requested. Check your email.'); } catch (e) { if (context.mounted) notify(context, '$e'); } }, child: const Text('Forgot password?')),
  ])))))));
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  int tab = 0;
  String filter = 'All', search = '';
  void report(String type) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReportPage(type: type)));
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Campus Lost & Found'), backgroundColor: blue, foregroundColor: Colors.white),
    body: tab == 3 ? const InboxPage() : tab == 2 ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircleAvatar(radius: 42, child: Icon(Icons.person, size: 48)), const SizedBox(height: 16),
      Text(auth.currentUser?.displayName ?? 'Student', style: Theme.of(context).textTheme.headlineSmall), Text(auth.currentUser?.email ?? ''), const SizedBox(height: 24),
      const SizedBox(height: 8),
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: admins.doc(auth.currentUser!.uid).snapshots(),
        builder: (context, snap) {
          if (snap.data?.data()?['enabled'] != true) return const SizedBox.shrink();
          return FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPage())),
            icon: const Icon(Icons.admin_panel_settings), label: const Text('Admin Panel'));
        }),
      FilledButton.icon(onPressed: () async { try { await auth.signOut(); } catch (e) { if (context.mounted) notify(context, '$e'); } }, icon: const Icon(Icons.logout), label: const Text('Logout')),
    ]))) : Column(children: [
      if (tab == 0) Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Find what matters', style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 12),

        Row(children: [Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700), onPressed: () => report('Lost'), icon: const Icon(Icons.search), label: const Text('Report Lost'))), const SizedBox(width: 8), Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700), onPressed: () => report('Found'), icon: const Icon(Icons.check_circle), label: const Text('Report Found')))]), const SizedBox(height: 12),
        TextField(onChanged: (v) => setState(() => search = v.toLowerCase()), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search items or locations')),
        Wrap(spacing: 8, children: ['All','Lost','Found'].map((v) => ChoiceChip(label: Text(v), selected: filter == v, onSelected: (_) => setState(() => filter = v))).toList()),
      ])) else const Padding(padding: EdgeInsets.all(16), child: Text('My reported items', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: items.orderBy('createdAt', descending: true).snapshots(), builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Database error: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snapshot.data!.docs.where((doc) {
          final d = doc.data();
          if (tab == 1) return d['ownerId'] == auth.currentUser?.uid;
          return d['resolved'] != true && (filter == 'All' || d['type'] == filter) && '${d['title']} ${d['location']} ${d['category']} ${d['description']}'.toLowerCase().contains(search);
        }).toList();
        if (docs.isEmpty) return Center(child: Text('No items to display.'));
        return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: docs.length, itemBuilder: (context, i) {
          final doc = docs[i], d = doc.data();
          final color = d['type'] == 'Lost' ? Colors.red.shade700 : Colors.green.shade700;
          return Card(child: ListTile(leading: d['photo'] is Blob ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory((d['photo'] as Blob).bytes, width: 56, height: 56, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image))) : CircleAvatar(backgroundColor: color, foregroundColor: Colors.white, child: Icon(d['type'] == 'Lost' ? Icons.search : Icons.check)), title: Text('${d['title']}'), subtitle: Text('${d['type']} • ${d['location']}\n${d['resolved'] == true ? 'Resolved' : d['category']}'), isThreeLine: true, trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(id: doc.id)))));
        });
      })),
    ]),
    bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v), destinations: const [NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'), NavigationDestination(icon: Icon(Icons.list_alt), label: 'My Items'), NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'), NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Messages')]),
  );
}

class ReportPage extends StatefulWidget {
  final String type;
  const ReportPage({super.key, required this.type});
  @override
  State<ReportPage> createState() => _ReportPageState();
}
class _ReportPageState extends State<ReportPage> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController(), location = TextEditingController(), description = TextEditingController(), contact = TextEditingController();
  String category = 'Other';
  DateTime date = DateTime.now();
  bool busy = false, picking = false;
  Uint8List? photo;
  final picker = ImagePicker();
  Future<void> acceptPhoto(XFile file) async {
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 250000) {
      notify(context, 'Photo too large. Try another picture (maximum 250 KB).');
      return;
    }
    setState(() => photo = bytes);
  }
  Future<void> pickPhoto(ImageSource source) async {
    setState(() => picking = true);
    try {
      final file = await picker.pickImage(source: source, maxWidth: 640, maxHeight: 640, imageQuality: 55);
      if (file != null) await acceptPhoto(file);
    } catch (e) { if (mounted) notify(context, 'Could not open image: $e'); }
    finally { if (mounted) setState(() => picking = false); }
  }
  @override
  void dispose() { title.dispose(); location.dispose(); description.dispose(); contact.dispose(); super.dispose(); }
  Future<void> submit() async {
    if (!verifiedUser(auth.currentUser)) { notify(context, 'Verify your DIU account first.'); return; }
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await items.add({'title': title.text.trim(), 'location': location.text.trim(), 'description': description.text.trim(), 'contact': cleanPhone(contact.text), 'category': category, 'type': widget.type, 'date': Timestamp.fromDate(date), 'createdAt': FieldValue.serverTimestamp(), 'ownerId': auth.currentUser!.uid, 'resolved': false, if (photo != null) 'photo': Blob(photo!)});
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) notify(context, '$e'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Widget field(TextEditingController c, String label, {int lines = 1}) => Padding(padding: const EdgeInsets.only(bottom: 14), child: TextFormField(controller: c, maxLines: lines, maxLength: lines > 1 ? 500 : 100, decoration: InputDecoration(labelText: label), keyboardType: c == contact ? TextInputType.phone : TextInputType.text, validator: (v) {
    if (v == null || v.trim().isEmpty) return 'Required';
    if (c == contact && !validPhone(v)) return 'Enter a valid phone number';
    return null;
  }));
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text('Report ${widget.type} Item')), body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    field(title, 'Item name'), DropdownButtonFormField<String>(initialValue: category, decoration: const InputDecoration(labelText: 'Category'), items: ['Other','Electronics','ID Card','Books','Bag','Keys','Wallet','Clothing'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(), onChanged: (v) => setState(() => category = v!)), const SizedBox(height: 14),
    field(location, 'Campus location'), OutlinedButton.icon(onPressed: () async { final picked = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime.now()); if (picked != null && mounted) setState(() => date = picked); }, icon: const Icon(Icons.calendar_today), label: Text('Date: ${date.day}/${date.month}/${date.year}')), const SizedBox(height: 14),
    field(description, 'Description', lines: 3),
    const Text('Item photo (optional)', style: TextStyle(fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    if (photo != null) ...[
      ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(photo!, height: 200, fit: BoxFit.contain)),
      TextButton.icon(onPressed: busy || picking ? null : () => setState(() => photo = null), icon: const Icon(Icons.delete_outline), label: const Text('Remove photo')),
    ],
    OutlinedButton.icon(onPressed: busy || picking ? null : () => pickPhoto(ImageSource.camera), icon: const Icon(Icons.camera_alt), label: Text(photo == null ? 'Capture picture' : 'Retake picture')),
    OutlinedButton.icon(onPressed: busy || picking ? null : () => pickPhoto(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('Choose from gallery')),
    const SizedBox(height: 14), field(contact, 'Contact mobile number'), const Text('Your number and photo will be visible to verified DIU users. Do not upload private ID details.'), const SizedBox(height: 16), FilledButton(onPressed: busy || picking ? null : submit, child: Text(busy ? 'Submitting...' : 'Submit report')),
  ]))));
}

class DetailPage extends StatelessWidget {
  final String id;
  const DetailPage({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Item details')), body: StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream: items.doc(id).snapshots(), builder: (context, snapshot) {
    if (snapshot.hasError) return Center(child: Text('${snapshot.error}'));
    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
    final d = snapshot.data!.data();
    if (d == null) return const Center(child: Text('Report removed.'));
    final own = auth.currentUser != null && d['ownerId'] == auth.currentUser?.uid;
    final date = (d['date'] as Timestamp?)?.toDate();
    return ListView(padding: const EdgeInsets.all(24), children: [
      if (d['photo'] is Blob) ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory((d['photo'] as Blob).bytes, height: 260, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 80))) else Icon(d['type'] == 'Lost' ? Icons.search : Icons.check_circle, size: 80, color: blue),
      Text('${d['title']}', style: Theme.of(context).textTheme.headlineMedium), const SizedBox(height: 16),
      for (final entry in {'Status': d['resolved'] == true ? 'Resolved' : d['type'], 'Category': d['category'], 'Location': d['location'], 'Date': date == null ? 'Unknown' : '${date.day}/${date.month}/${date.year}', 'Description': d['description'], 'Contact': d['contact']}.entries) ...[Text(entry.key, style: const TextStyle(fontWeight: FontWeight.bold)), SelectableText('${entry.value}'), const Divider()],
      if (!own && d['ownerId'] is String) ...[
        FilledButton.icon(onPressed: () => openItemChat(context, id, d),
          icon: const Icon(Icons.chat), label: const Text('Send In-App Message')),
        if (validPhone('${d['contact']}')) ...[
          OutlinedButton.icon(onPressed: () => openPhone(context, '${d['contact']}', 'sms'),
            icon: const Icon(Icons.sms), label: const Text('Send SMS')),
          OutlinedButton.icon(onPressed: () => openPhone(context, '${d['contact']}', 'tel'),
            icon: const Icon(Icons.call), label: const Text('Call Now')),
        ],
      ],
      if (own && d['resolved'] != true) FilledButton(onPressed: () async { try { await items.doc(id).update({'resolved': true}); if (context.mounted) notify(context, 'Marked as resolved'); } catch (e) { if (context.mounted) notify(context, '$e'); } }, child: const Text('Mark as resolved')),
      if (own) TextButton(onPressed: () async { final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Delete report?'), content: const Text('This cannot be undone.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))])); if (yes != true) return; try { await items.doc(id).delete(); if (context.mounted) Navigator.pop(context); } catch (e) { if (context.mounted) notify(context, '$e'); } }, child: const Text('Delete report')),
    ]);
  }));
}

class AccessNotice extends StatelessWidget {
  final String message;
  const AccessNotice({super.key, required this.message});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Campus Lost & Found')),
    body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
      mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.lock_outline, color: blue, size: 64),
        const SizedBox(height: 16), Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 20),
        FilledButton(onPressed: () async { await auth.signOut(); }, child: const Text('Back to login')),
      ],
    ))),
  );
}

class VerificationPage extends StatefulWidget {
  const VerificationPage({super.key});
  @override
  State<VerificationPage> createState() => _VerificationPageState();
}
class _VerificationPageState extends State<VerificationPage> {
  bool busy = false;
  Future<void> verifyAction(bool resend) async {
    setState(() => busy = true);
    try {
      final u = auth.currentUser;
      if (u == null) return;
      if (resend) {
        await u.sendEmailVerification();
        if (mounted) notify(context, 'Verification email sent. Check your inbox or spam.');
      } else {
        await u.reload();
        await auth.currentUser?.getIdToken(true);
        if (mounted && auth.currentUser?.emailVerified != true) {
          notify(context, 'Email is not verified yet. Open the verification link first.');
        }
      }
    } catch (e) {
      if (mounted) notify(context, '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verify DIU email')),
    body: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Icon(Icons.mark_email_unread_outlined, size: 80, color: blue),
        const SizedBox(height: 16),
        Text('Verify ${auth.currentUser?.email ?? "your university email"}',
          style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        const Text('Open the verification link in your DIU email inbox, then return here. If you did not receive a link, tap Resend email.', textAlign: TextAlign.center),
        const SizedBox(height: 20),
        FilledButton(onPressed: busy ? null : () => verifyAction(false), child: const Text('I have verified my email')),
        OutlinedButton(onPressed: busy ? null : () => verifyAction(true), child: const Text('Resend email')),
        TextButton(onPressed: busy ? null : () async { await auth.signOut(); }, child: const Text('Back to login')),
      ],
    ))),
  );
}

// A verified session must refresh its token and pass the server-side block check.
class StudentGate extends StatefulWidget {
  final String uid;
  const StudentGate({super.key, required this.uid});
  @override
  State<StudentGate> createState() => _StudentGateState();
}
class _StudentGateState extends State<StudentGate> {
  late Future<void> tokenReady;
  late Stream<DocumentSnapshot<Map<String, dynamic>>> blockStream;
  @override
  void initState() {
    super.initState();
    tokenReady = refreshSession();
    blockStream = blocked.doc(widget.uid).snapshots(includeMetadataChanges: true);
  }
  Future<void> refreshSession() async {
    final u = auth.currentUser!;
    await u.reload();
    if (!verifiedUser(auth.currentUser)) throw StateError('DIU verification required.');
    await auth.currentUser!.getIdToken(true);
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: tokenReady,
    builder: (context, token) {
      if (token.hasError) return AccessNotice(message: 'Unable to verify session. Check your connection and log in again.\n${token.error}');
      if (token.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: blockStream,
        builder: (context, snap) {
          if (snap.hasError) return AccessNotice(message: 'Could not check access: ${snap.error}');
          if (!snap.hasData || snap.data!.metadata.isFromCache) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (snap.data!.exists) return const AccessNotice(message: 'Your account has been blocked by the administrator.');
          return MemberHome(key: ValueKey(widget.uid));
        },
      );
    },
  );
}

class MemberHome extends StatefulWidget {
  const MemberHome({super.key});
  @override
  State<MemberHome> createState() => _MemberHomeState();
}
class _MemberHomeState extends State<MemberHome> {
  late Future<void> ready;
  @override
  void initState() {
    super.initState();
    ready = saveProfile();
  }
  Future<void> saveProfile() async {
    final u = auth.currentUser!;
    final n = (u.displayName ?? '').trim();
    await members.doc(u.uid).set({
      'name': n.isEmpty ? 'DIU Student' : (n.length > 100 ? n.substring(0,100) : n),
      'email': u.email!,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: ready,
    builder: (context, snap) {
      if (snap.hasError) return AccessNotice(message: 'Could not prepare your profile: ${snap.error}');
      if (snap.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return const HomePage();
    },
  );
}

// Only the two conversation participants can read or send messages.
Future<void> openItemChat(BuildContext context, String itemId, Map<String,dynamic> data) async {
  final uid = auth.currentUser?.uid;
  final owner = data['ownerId'];
  if (uid == null || owner is! String || owner == uid) return;
  final chatId = '${itemId}_$uid';
  try {
    // Reopening the same report conversation uses the same document.
    await chats.doc(chatId).set({
      'itemId': itemId,
      'itemTitle': data['title'],
      'ownerId': owner,
      'requesterId': uid,
      'participants': [uid, owner],
    });
    if (context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(chatId: chatId, title: '${data['title']}')));
    }
  } catch (e) {
    if (context.mounted) notify(context, 'Chat could not be opened. For an old guest report, try SMS if a number is available. ($e)');
  }
}

class InboxPage extends StatelessWidget {
  const InboxPage({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
    stream: chats.where('participants', arrayContains: auth.currentUser!.uid).snapshots(),
    builder: (context, snap) {
      if (snap.hasError) return Center(child: Text('Messages error: ${snap.error}'));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final all = snap.data!.docs;
      if (all.isEmpty) return const Center(child: Text('No conversations yet. Open a report to send a message.', textAlign: TextAlign.center));
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Padding(padding: EdgeInsets.all(8), child: Text('Your messages', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
          for (final doc in all) Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.chat_bubble_outline)),
            title: Text('${doc.data()['itemTitle']}'),
            subtitle: Text(doc.data()['ownerId'] == auth.currentUser!.uid
                ? 'Student inquiry • ${doc.data()['requesterId'].toString().split('').take(6).join()}'
                : 'Conversation with reporter'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ChatPage(chatId: doc.id, title: '${doc.data()['itemTitle']}'))),
          )),
        ],
      );
    },
  );
}

class ChatPage extends StatefulWidget {
  final String chatId, title;
  const ChatPage({super.key, required this.chatId, required this.title});
  @override
  State<ChatPage> createState() => _ChatPageState();
}
class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  bool sending = false;
  late final messageList = chats.doc(widget.chatId).collection('messages');
  @override
  void dispose() { input.dispose(); super.dispose(); }
  Future<void> send() async {
    final text = input.text.trim();
    final uid = auth.currentUser?.uid;
    if (text.isEmpty || text.length > 1000 || uid == null || sending) return;
    setState(() => sending = true);
    try {
      await messageList.add({'senderId': uid, 'text': text, 'createdAt': FieldValue.serverTimestamp()});
      if (mounted) input.clear();
    } catch (e) {
      if (mounted) notify(context, 'Message failed: $e');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(child: Column(children: [
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
        stream: messageList.orderBy('createdAt', descending: true).limit(100).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Chat error: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('Start a conversation about this item.'));
          return ListView.builder(
            reverse: true, padding: const EdgeInsets.all(12), itemCount: docs.length,
            itemBuilder: (context, index) {
              final message = docs[index].data();
              final mine = message['senderId'] == auth.currentUser?.uid;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                  decoration: BoxDecoration(color: mine ? blue : Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Text('${message['text']}', style: TextStyle(color: mine ? Colors.white : Colors.black87)),
                ),
              );
            },
          );
        },
      )),
      Padding(padding: const EdgeInsets.all(10), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: TextField(controller: input, enabled: !sending, maxLength: 1000, maxLines: 3, minLines: 1,
          decoration: const InputDecoration(hintText: 'Type a message', counterText: ''))),
        IconButton(onPressed: sending ? null : send, icon: const Icon(Icons.send, color: blue), tooltip: 'Send message'),
      ])),
    ])),
  );
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
    stream: admins.doc(auth.currentUser!.uid).snapshots(),
    builder: (context, snap) {
      if (snap.hasError) return Scaffold(appBar: AppBar(title: const Text('Admin Panel')), body: const Center(child: Text('Access denied.')));
      if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (snap.data!.data()?['enabled'] != true) return Scaffold(appBar: AppBar(title: const Text('Admin Panel')), body: const Center(child: Text('Admin access required.')));
      return DefaultTabController(length: 2, child: Scaffold(
        appBar: AppBar(title: const Text('Admin Panel'), bottom: const TabBar(tabs: [
          Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Reports'),
          Tab(icon: Icon(Icons.people_outline), text: 'Students'),
        ])),
        body: const TabBarView(children: [AdminReports(), AdminStudents()]),
      ));
    },
  );
}

class AdminReports extends StatelessWidget {
  const AdminReports({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
    stream: items.orderBy('createdAt', descending: true).snapshots(),
    builder: (context, snap) {
      if (snap.hasError) return Center(child: Text('${snap.error}'));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final docs = snap.data!.docs;
      int count(String type) => docs.where((d) => d.data()['type'] == type).length;
      final resolved = docs.where((d) => d.data()['resolved'] == true).length;
      return ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Wrap(spacing: 16, runSpacing: 12, children: [
          Text('Total: ${docs.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('Lost: ${count('Lost')}'), Text('Found: ${count('Found')}'), Text('Resolved: $resolved'),
        ]))),
        if (docs.isEmpty) const Center(child: Text('No reports yet.')),
        for (final doc in docs) Card(child: ListTile(
          title: Text('${doc.data()['title']}'),
          subtitle: Text('${doc.data()['type']} • ${doc.data()['location']}\n${doc.data()['resolved'] == true ? 'Resolved' : 'Active'}'),
          isThreeLine: true,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(id: doc.id))),
          trailing: PopupMenuButton<String>(
            onSelected: (action) async {
              if (!await confirmAction(context, action == 'delete' ? 'Delete report?' : 'Resolve report?',
                  action == 'delete' ? 'This permanently removes the report.' : 'This will mark the report as resolved.')) return;
              try {
                if (action == 'delete') { await doc.reference.delete(); }
                else { await doc.reference.update({'resolved': true}); }
                if (context.mounted) notify(context, 'Report updated.');
              } catch (e) { if (context.mounted) notify(context, '$e'); }
            },
            itemBuilder: (_) => [
              if (doc.data()['resolved'] != true) const PopupMenuItem(value: 'resolve', child: Text('Mark resolved')),
              const PopupMenuItem(value: 'delete', child: Text('Delete report')),
            ],
          ),
        )),
      ]);
    },
  );
}

class AdminStudents extends StatelessWidget {
  const AdminStudents({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
    stream: members.snapshots(),
    builder: (context, snap) {
      if (snap.hasError) return Center(child: Text('${snap.error}'));
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      final docs = snap.data!.docs;
      return ListView(padding: const EdgeInsets.all(12), children: [
        Padding(padding: const EdgeInsets.all(12), child: Text('Verified members: ${docs.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
        for (final doc in docs) StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
          stream: blocked.doc(doc.id).snapshots(),
          builder: (context, state) {
            final isBlocked = state.data?.exists == true;
            return Card(child: ListTile(
              title: Text('${doc.data()['name']}'),
              subtitle: Text('${doc.data()['email']}\n${isBlocked ? 'Blocked' : 'Active'}'),
              isThreeLine: true,
              trailing: doc.id == auth.currentUser!.uid ? const Text('You') :
                TextButton(onPressed: !state.hasData ? null : () async {
                  if (!await confirmAction(context, isBlocked ? 'Unblock student?' : 'Block student?',
                      isBlocked ? 'Restore this student’s access.' : 'This student will no longer be able to use the online app.')) return;
                  try {
                    if (isBlocked) { await blocked.doc(doc.id).delete(); }
                    else { await blocked.doc(doc.id).set({'blocked': true}); }
                    if (context.mounted) notify(context, 'Student access updated.');
                  } catch (e) { if (context.mounted) notify(context, '$e'); }
                }, child: Text(isBlocked ? 'Unblock' : 'Block')),
            ));
          },
        ),
      ]);
    },
  );
}
