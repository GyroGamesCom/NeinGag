import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neingag/core/accounts.dart';
import 'package:neingag/core/api/api.dart';
import 'package:neingag/models/models.dart';
import 'package:neingag/state/app_state.dart';
import 'package:neingag/ui/shell/account_switcher.dart';
import 'package:neingag/ui/shell/app_drawer.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppUser accountUser(String id, String handle) => AppUser(
  userId: 'u_$id',
  accountId: id,
  loginName: handle,
  fullName: '$handle Smith',
);

AuthSession sessionFor(AppUser user, String token) => AuthSession(
  token: token,
  expiry: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
  user: user,
  commentAuth: 'comment-$token',
  notiAuth: 'noti-$token',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('account switcher storage', () {
    test('keeps several accounts and replaces renewed sessions', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AccountStore(prefs);
      await store.load();
      final alice = accountUser('a_alice', 'alice');
      final bob = accountUser('a_bob', 'bob');

      await store.remember(sessionFor(alice, 'alice-1'), loginMethod: 1);
      await store.remember(sessionFor(bob, 'bob-1'), loginMethod: 4);

      expect(store.accounts.map((a) => a.handle), ['bob', 'alice']);

      final renewed = await store.remember(
        sessionFor(alice, 'alice-2'),
        loginMethod: 1,
      );
      expect(renewed, isNotNull);
      expect(store.accounts.length, 2);
      expect(store.accounts.first.handle, 'alice');
      expect(store.accounts.first.session.token, 'alice-2');

      final reloaded = AccountStore(await SharedPreferences.getInstance());
      await reloaded.load();
      expect(reloaded.accounts.length, 2);
      expect(
        reloaded.byId('account:a_bob')?.session.commentAuth,
        'comment-bob-1',
      );
    });

    test('never stores guests or empty tokens', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AccountStore(prefs);
      await store.load();

      await store.remember(
        const AuthSession(
          token: 'guest',
          expiry: 0,
          user: AppUser(loginName: 'guest'),
        ),
        loginMethod: 0,
      );
      await store.remember(
        AuthSession(
          token: '',
          expiry: 0,
          user: accountUser('a_empty', 'empty'),
        ),
        loginMethod: 1,
      );

      expect(store.accounts, isEmpty);
      expect(prefs.getString('saved_accounts_v1'), isNull);
    });

    test('ignores corrupt stored data instead of failing startup', () async {
      SharedPreferences.setMockInitialValues({'saved_accounts_v1': 'not json'});
      final prefs = await SharedPreferences.getInstance();
      final store = AccountStore(prefs);
      await store.load();
      expect(store.accounts, isEmpty);

      SharedPreferences.setMockInitialValues({
        'saved_accounts_v1': '[{"user": null, "token": "t"}]',
      });
      final second = AccountStore(await SharedPreferences.getInstance());
      await second.load();
      expect(second.accounts, isEmpty);
    });

    test('forgets the active account on logout', () async {
      final prefs = await SharedPreferences.getInstance();
      final store = AccountStore(prefs);
      await store.load();
      final alice = accountUser('a_alice', 'alice');
      final bob = accountUser('a_bob', 'bob');
      await store.remember(sessionFor(alice, 'alice'), loginMethod: 1);
      await store.remember(sessionFor(bob, 'bob'), loginMethod: 1);

      final api = Api(prefs);
      await api.activateSession(sessionFor(bob, 'bob'), loginMethod: 1);
      await store.forgetCurrent(api);

      expect(store.accounts.map((a) => a.handle), ['alice']);
    });
  });

  group('session activation', () {
    test('replaces every credential of the previous account', () async {
      SharedPreferences.setMockInitialValues({
        'token': 'old-token',
        'token_expiry': 123,
        'login_method': 4,
        'comment_auth': 'old-comment',
        'noti_auth': 'old-noti',
      });
      final prefs = await SharedPreferences.getInstance();
      final api = Api(prefs);

      final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      await api.activateSession(
        AuthSession(
          token: 'new-token',
          expiry: expiry,
          user: accountUser('a_new', 'new'),
          commentAuth: 'new-comment',
        ),
        loginMethod: 1,
      );

      expect(api.activeSession?.token, 'new-token');
      expect(api.activeSession?.isExpired, isFalse);
      expect(api.user?.handle, 'new');
      expect(api.loginMethod, 1);
      expect(prefs.getString('token'), 'new-token');
      expect(prefs.getInt('token_expiry'), expiry);
      expect(prefs.getInt('login_method'), 1);
      expect(prefs.getString('comment_auth'), 'new-comment');
      expect(prefs.getString('noti_auth'), isNull);
    });
  });

  group('account switcher sheet', () {
    testWidgets('the drawer account card opens the switcher', (tester) async {
      final alice = accountUser('a_alice', 'alice');
      final app = _FakeAppState([
        SavedAccount(
          session: sessionFor(alice, 'alice-token'),
          loginMethod: 1,
          lastUsed: 1,
        ),
      ], alice);
      final scaffold = GlobalKey<ScaffoldState>();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: Scaffold(
              key: scaffold,
              drawer: AppDrawer(onOpen: (_) {}, onCreatePost: () {}),
              body: const SizedBox.shrink(),
            ),
          ),
        ),
      );

      scaffold.currentState!.openDrawer();
      await tester.pumpAndSettle();

      expect(find.text('Switch account'), findsOneWidget);
      await tester.tap(find.text('alice'));
      await tester.pumpAndSettle();

      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('View profile'), findsOneWidget);
    });

    testWidgets('lists saved accounts and switches to the tapped one', (
      tester,
    ) async {
      final alice = accountUser('a_alice', 'alice');
      final bob = accountUser('a_bob', 'bob');
      final app = _FakeAppState([
        SavedAccount(
          session: sessionFor(bob, 'bob-token'),
          loginMethod: 1,
          lastUsed: 2,
        ),
        SavedAccount(
          session: sessionFor(alice, 'alice-token'),
          loginMethod: 1,
          lastUsed: 1,
        ),
      ], alice);

      AccountSwitcherOutcome? outcome;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    outcome = await showAccountSwitcher(context);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('alice'), findsOneWidget);
      expect(find.text('bob'), findsOneWidget);

      await tester.tap(find.text('bob'));
      await tester.pumpAndSettle();

      expect(app.switched?.handle, 'bob');
      expect(outcome, AccountSwitcherOutcome.switched);
      expect(find.text('Accounts'), findsNothing);
    });

    testWidgets('asks for the login form from Add account', (tester) async {
      final app = _FakeAppState([], null);
      AccountSwitcherOutcome? outcome;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    outcome = await showAccountSwitcher(context);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add account'));
      await tester.pumpAndSettle();

      expect(outcome, AccountSwitcherOutcome.addAccount);
    });
  });
}

class _FakeAppState extends AppState {
  _FakeAppState(this._savedAccounts, this._user);

  final List<SavedAccount> _savedAccounts;
  final AppUser? _user;

  SavedAccount? switched;

  @override
  List<SavedAccount> get savedAccounts => _savedAccounts;

  @override
  AppUser? get user => _user;

  @override
  bool get isLoggedIn => _user != null && !_user.isGuest;

  @override
  Future<void> switchAccount(SavedAccount account) async {
    switched = account;
  }

  @override
  Future<void> switchToGuest() async {}

  @override
  Future<void> removeSavedAccount(SavedAccount account) async {
    _savedAccounts.remove(account);
    notifyListeners();
  }
}
