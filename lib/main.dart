import 'package:flutter/material.dart';
import 'package:encrypted_shared_preferences/encrypted_shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
// Conditional import: use Floor-backed DB on native (io) platforms, and the
// in-memory web fallback on web. This avoids duplicate-export analysis issues.
import 'src/db/app_database.dart'
  if (dart.library.io) 'src/db/app_database.dart';

class UserRepository {
  final EncryptedSharedPreferences _prefs = EncryptedSharedPreferences();

  String username = '';
  String password = '';
  String firstName = '';
  String lastName = '';
  String phone = '';
  String email = '';

  Future<void> loadData() async {
    try {
      final u = await _prefs.getString('username');
      final p = await _prefs.getString('password');
      final f = await _prefs.getString('firstName');
      final l = await _prefs.getString('lastName');
      final ph = await _prefs.getString('phone');
      final e = await _prefs.getString('email');

      username = u; // values are empty string if not present
      password = p;
      firstName = f;
      lastName = l;
      phone = ph;
      email = e;
    } catch (e) {
      // ignore errors for now
    }
  }

  Future<void> saveData() async {
    await _prefs.setString('username', username);
    await _prefs.setString('password', password);
    await _prefs.setString('firstName', firstName);
    await _prefs.setString('lastName', lastName);
    await _prefs.setString('phone', phone);
    await _prefs.setString('email', email);
  }

  Future<void> clearData() async {
    await _prefs.remove('username');
    await _prefs.remove('password');
    await _prefs.remove('firstName');
    await _prefs.remove('lastName');
    await _prefs.remove('phone');
    await _prefs.remove('email');
    username = '';
    password = '';
    firstName = '';
    lastName = '';
    phone = '';
    email = '';
  }
}


Widget ListPage({String? name}) => _ListPageWidget(name: name);

class _ListPageWidget extends StatefulWidget {
  final String? name;
  const _ListPageWidget({this.name});

  @override
  State<_ListPageWidget> createState() => _ListPageWidgetState();
}

class _ListPageWidgetState extends State<_ListPageWidget> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _qtyController = TextEditingController(text: '1');
  AppDatabase? _database;
  ShoppingItemDao? _dao;
  List<ShoppingItem> _items = [];
  ShoppingItem? _selectedItem; // Track the selected item
  bool _showDetails = false; // Track whether to show details
  final UserRepository _repo = UserRepository(); // Add UserRepository instance

  @override
  void dispose() {
    _nameController.dispose();
    _qtyController.dispose();
    // Floor-generated DB offers a close() on the database; call if available.
    _database = null;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initDb();
    _repo.loadData(); // Load user data to get the first name
  }

  Future<void> _initDb() async {
    try {
      _database = await $FloorAppDatabase.databaseBuilder('app_database.db').build();
      _dao = _database?.shoppingItemDao;
      if (_dao != null) {
        final list = await _dao!.findAllItems();
        setState(() => _items = list);
      }
    } catch (e) {
      // fall back to empty list.
      setState(() => _items = []);
      // Optionally inform the user
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Database unavailable: $e')));
        }
      });
    }
  }

  Future<void> _addItem() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final qty = int.tryParse(_qtyController.text.trim()) ?? 1;
    final item = ShoppingItem(id: null, name: name, quantity: qty);
    if (_dao != null) {
      await _dao!.insertItem(item);
      final list = await _dao!.findAllItems();
      setState(() {
        _items = list;
      });
    } else {
      // fallback in-memory if DAO not available
      setState(() {
        _items.add(item);
      });
    }
    _nameController.clear();
    _qtyController.text = '1';
  }

  Future<void> _removeAt(int idx) async {
    final item = _items[idx];
    if (_dao != null) {
      await _dao!.deleteItem(item);
      final list = await _dao!.findAllItems();
      setState(() => _items = list);
    } else {
      setState(() => _items.removeAt(idx));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width > 600;

    return Scaffold(
      appBar: AppBar(
        title: Text(_showDetails && !isWideScreen ? 'Item Details' : 'Shopping List'),
        leading: _showDetails && !isWideScreen
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () {
                  setState(() {
                    _showDetails = false;
                  });
                },
              )
            : null,
      ),
      body: isWideScreen
          ? Row(
              children: [
                Expanded(
                  flex: 2,
                  child: _buildListView(),
                ),
                if (_selectedItem != null)
                  Expanded(
                    flex: 1,
                    child: _buildDetailsView(),
                  ),
              ],
            )
          : _showDetails
              ? _buildDetailsView()
              : _buildListView(),
    );
  }

  Widget _buildListView() {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        children: [
          // Welcome header
          Padding(
            padding: const EdgeInsets.only(bottom: 12.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Welcome, ${_repo.firstName.isNotEmpty ? _repo.firstName : 'guest'}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Item name', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: TextField(
                  controller: _qtyController,
                  decoration: const InputDecoration(labelText: 'Qty', border: OutlineInputBorder()),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: _addItem, child: const Text('Add')),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _items.isEmpty
                ? const Center(child: Text('There are no items in the list'))
                : ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (c, i) {
                      final it = _items[i];
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedItem = it;
                            _showDetails = true;
                          });
                        },
                        onLongPress: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (c2) => AlertDialog(
                              title: const Text('Delete item'),
                              content: Text('Delete "${it.name}"?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(c2).pop(false), child: const Text('No')),
                                TextButton(onPressed: () => Navigator.of(c2).pop(true), child: const Text('Yes')),
                              ],
                            ),
                          );
                          if (ok == true) _removeAt(i);
                        },
                        child: ListTile(
                          leading: Text('${i + 1}. ${it.name}'),
                          trailing: Text('${it.quantity}'),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsView() {
    return Container(
      color: Colors.grey[200],
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Item Details', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Text('Name: ${_selectedItem!.name}', style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text('Quantity: ${_selectedItem!.quantity}', style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text('ID: ${_selectedItem!.id}', style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

void main() {
  runApp(const MyApp());
}

class ProfilePage extends StatefulWidget {
  final String loginName;
  final UserRepository repo;
  const ProfilePage({super.key, required this.loginName, required this.repo});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // populate controllers from repository (should already be loaded on login)
    _firstNameController.text = widget.repo.firstName;
    _lastNameController.text = widget.repo.lastName;
    _phoneController.text = widget.repo.phone;
    _emailController.text = widget.repo.email;

    // save changes whenever the fields change
    _firstNameController.addListener(() {
      widget.repo.firstName = _firstNameController.text;
      widget.repo.saveData();
    });
    _lastNameController.addListener(() {
      widget.repo.lastName = _lastNameController.text;
      widget.repo.saveData();
    });
    _phoneController.addListener(() {
      widget.repo.phone = _phoneController.text;
      widget.repo.saveData();
    });
    _emailController.addListener(() {
      widget.repo.email = _emailController.text;
      widget.repo.saveData();
    });

    // Show welcome SnackBar after the first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Welcome Back ${widget.loginName}')),
      );
    });
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _firstNameController,
                decoration: const InputDecoration(labelText: 'First Name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _lastNameController,
                decoration: const InputDecoration(labelText: 'Last Name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Flexible(
                    child: TextField(
                      controller: _phoneController,
                      decoration: const InputDecoration(labelText: 'Phone Number', border: OutlineInputBorder()),
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final tel = _phoneController.text.trim();
                      if (tel.isNotEmpty) {
                        final uri = Uri.parse('tel:$tel');
                        try {
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri);
                          } else {
                            // show unsupported dialog
                            showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Not supported'),
                                content: const Text('Telephone calls are not supported on this device.'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(context).pop(),
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            );
                          }
                        } catch (e) {
                          showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Error'),
                              content: Text('Unable to start phone dialer: $e'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          );
                        }
                      }
                    },
                    child: const Icon(Icons.call),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final tel = _phoneController.text.trim();
                      if (tel.isNotEmpty) {
                        final uri = Uri.parse('sms:$tel');
                        try {
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri);
                          } else {
                            showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Not supported'),
                                content: const Text('SMS is not supported on this device.'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(context).pop(),
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            );
                          }
                        } catch (e) {
                          showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Error'),
                              content: Text('Unable to start SMS app: $e'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          );
                        }
                      }
                    },
                    child: const Icon(Icons.message),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Flexible(
                    child: TextField(
                      controller: _emailController,
                      decoration: const InputDecoration(labelText: 'Email address', border: OutlineInputBorder()),
                      keyboardType: TextInputType.emailAddress,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final email = _emailController.text.trim();
                      if (email.isNotEmpty) {
                        final uri = Uri(scheme: 'mailto', path: email);
                        try {
                          if (await canLaunchUrl(uri)) {
                            // request an external application (works better for me bc i test in chrome)
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          } else {
                            showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Not supported'),
                                content: const Text('Email is not supported on this device.'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(context).pop(),
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            );
                          }
                        } catch (e) {
                          showDialog<void>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Error'),
                              content: Text('Unable to start email app: $e'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          );
                        }
                      }
                    },
                    child: const Icon(Icons.mail),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => ListPage()));
                },
                child: const Text('Open Shopping List'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        // This is the theme of your application.
        //
        // TRY THIS: Try running your application with "flutter run". You'll see
        // the application has a purple toolbar. Then, without quitting the app,
        // try changing the seedColor in the colorScheme below to Colors.green
        // and then invoke "hot reload" (save your changes or press the "hot
        // reload" button in a Flutter-supported IDE, or press "r" if you used
        // the command line to start the app).
        //
        // Notice that the counter didn't reset back to zero; the application
        // state is not lost during the reload. To reset the state, use hot
        // restart instead.
        //
        // This works for code too, not just values: Most code changes can be
        // tested with just a hot reload.
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final UserRepository _repo = UserRepository();

  @override
  void initState() {
    super.initState();
    _loadLoginInfo();
  }

  Future<void> _loadLoginInfo() async {
    await _repo.loadData();
    if (_repo.username.isNotEmpty && _repo.password.isNotEmpty) {
      _loginFlag.text = _repo.username;
      _passwordFlag.text = _repo.password;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your saved login information has been loaded.')),
        );
      });
    }
  }
  final TextEditingController _loginFlag = TextEditingController();
  final TextEditingController _passwordFlag = TextEditingController();

  var _imageSource = '../assets/images/question-mark.png';


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Login'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _loginFlag,
              decoration: const InputDecoration(
                labelText: 'Login',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passwordFlag,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () async {
                String password = _passwordFlag.text;
                print('Password entered: $password');
                if (password == 'QWERTY123') {
                  setState(() {
                    _imageSource = '../assets/images/idea.png';
                  });
                  //changes state after successful login.
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ProfilePage(loginName: _loginFlag.text, repo: _repo),
                      ),
                    );
                } else if (password != 'ASDF') {
                  setState(() {
                    _imageSource = '../assets/images/stop.png';
                  });
                }

                //alert popup 
                showDialog(
                  context: context,
                  builder: (BuildContext context) {
                    return AlertDialog(
                      title: const Text('Save Login Information'),
                      content: const Text('Would you like to save your username and password for next time you login?'),
                      actions: [
                        TextButton(
                          onPressed: () async {
                            //save credentials via repository
                            _repo.username = _loginFlag.text;
                            _repo.password = _passwordFlag.text;
                            await _repo.saveData();
                            Navigator.of(context).pop();
                          },
                          child: const Text('Yes'),
                        ),
                        TextButton(
                          onPressed: () async {
                            //do not save credentials - clear repository
                            await _repo.clearData();
                            Navigator.of(context).pop();
                          },
                          child: const Text('No'),
                        ),
                      ],
                    );
                  },
                );
              },
              child: const Text('Login'),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 300,
              height: 300,
              child: Semantics(
                label: _imageSource.contains('question-mark')
                    ? 'Question mark picture.'
                    : _imageSource.contains('idea')
                        ? 'Light bulb picture.'
                        : _imageSource.contains('stop')
                            ? 'Stop sign picture.'
                            : 'Login picture',
                child: Image.asset(
                  _imageSource,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  double _counter = 0.0;

  void _incrementCounter() {
    setState(() {
      _counter += 1.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // TRY THIS: Try changing the color here to a specific color (to
        // Colors.amber, perhaps?) and trigger a hot reload to see the AppBar
        // change color while the other colors stay the same.
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        // Here we take the value from the MyHomePage object that was created by
        // the App.build method, and use it to set our appbar title.
        title: Text(widget.title),
      ),
      body: Center(
        // Center is a layout widget. It takes a single child and positions it
        // in the middle of the parent.
        child: Column(
          // Column is also a layout widget. It takes a list of children and
          // arranges them vertically. By default, it sizes itself to fit its
          // children horizontally, and tries to be as tall as its parent.
          //
          // Column has various properties to control how it sizes itself and
          // how it positions its children. Here we use mainAxisAlignment to
          // center the children vertically; the main axis here is the vertical
          // axis because Columns are vertical (the cross axis would be
          // horizontal).
          //
          // TRY THIS: Invoke "debug painting" (choose the "Toggle Debug Paint"
          // action in the IDE, or press "p" in the console), to see the
          // wireframe for each widget.
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Text('You pressed the button this many times:'),
            Text(
              '$_counter',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ), 
   );
  }
}
