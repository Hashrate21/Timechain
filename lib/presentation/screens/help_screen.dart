import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/theme_unlock.dart';
import '../../core/theme/app_colors.dart';
import '../../data/database/theme_unlocks.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';

class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key});

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen>
    with SingleTickerProviderStateMixin {
  late final _searchController = TextEditingController(
    text: SessionViewState.helpSearch,
  );
  final FocusNode _searchFocusNode = FocusNode();
  late String _query = SessionViewState.helpSearch.trim().toLowerCase();
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 3,
      vsync: this,
      initialIndex: SessionViewState.helpTab.clamp(0, 2),
    );
    _tabs.addListener(() {
      SessionViewState.helpTab = _tabs.index;
    });
  }

  @override
  void dispose() {
    SessionViewState.helpTab = _tabs.index;
    _tabs.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _matchAny(Iterable<String> parts) {
    if (_query.isEmpty) return true;
    for (final p in parts) {
      if (p.toLowerCase().contains(_query)) return true;
    }
    return false;
  }

  Future<void> _onVersionLongPress() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _UnlockThemeDialog(),
    );

    if (!mounted) return;
    if (code == null || code.trim().isEmpty) return;

    final scheme = schemeForCode(code);
    if (scheme == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Invalid code')));
      return;
    }

    final unlocked =
        ref.read(unlockedSchemesProvider).valueOrNull ?? <AppColorScheme>{};
    if (unlocked.contains(scheme) || freeColorSchemes.contains(scheme)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Theme already available')));
      return;
    }

    await ThemeUnlocks.addUnlockedScheme(scheme);
    ref.invalidate(unlockedSchemesProvider);

    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Unlocked ${scheme.name}')));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(searchFocusRequestProvider, (_, _) {
      _searchFocusNode.requestFocus();
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _searchController.text.length,
      );
    });
    final colors = AppColors.of(context);

    final guideSections = <_GuideSection>[
      _GuideSection('Modes', [
        'Combined shows projection and actuals together.',
        'Projection Only is for planning.',
        'Actuals Only tracks real spending and accounts.',
        'You can switch modes by clicking the badge under the Timechain logo, or in Settings.',
        'Use the Add button at the bottom of the sidebar, or press Ctrl+N (⌘N on Mac) to add from any screen. Press Ctrl+Shift+N (⌘Shift+N) to add a planned item in Projection or Combined mode, and Ctrl+F (⌘F) to jump straight to search.',
      ]),
      _GuideSection('Month dashboard', [
        'Dashboards has a Month tab in every mode.',
        'It shows one month at a time: income, expenses, savings and net, plus what\'s left in each category.',
        'Use the month arrows under the header to move around. They change the month on the other screens too.',
        'Combined shows budget, plan and actual spending together. Past and current months compare what you spent with your budget, and a future month shows the plan.',
        'Projection Only shows your plan against your budget. Click a category to see its planned items and whether each one is paid, skipped, coming or overdue.',
        'Actuals Only shows what you actually spent and saved against the budgets you set. Click a category to see its transactions.',
        'In Combined mode, clicking a category shows both its planned items and its transactions.',
        'Still Coming, in Combined and Projection Only, lists planned items you haven\'t marked Paid or Skipped yet. If the date has already passed, the item is marked Overdue.',
      ]),
      _GuideSection('Calendar', [
        'Calendar sits under Dashboards in every mode and uses the shared month picker.',
        'Switch between Grid (a Sunday–Saturday month view) and Agenda (a compact list grouped by week with a mini month picker).',
        'Combined shows both planned items and actual transactions. Projection Only shows planned items, and Actuals Only shows transactions.',
        'Click any day to open the day panel with its income, expenses, net and full list of items.',
        'Totals add up your actual transactions on the day they happened, plus planned items for today or later that you haven\'t marked Paid or Skipped.',
        'In Combined and Projection Only, you can mark planned items Paid or Skipped (or Undo) right from the day panel, and the change updates Projection, Schedule and the Month dashboard.',
      ]),
      _GuideSection('Budget files', [
        'Each budget is a .db file on your computer.',
        'Use *Switch to pick from your library folder or recent files.',
        '*Open a .db from anywhere. Use *Save As to copy the current budget to a new file and switch to it.',
      ]),
      _GuideSection('Projection timeline', [
        'From/To chips set the range.',
        'Paid and Skipped affect the timeline.',
        'Paid on the timeline is not the same as an actual transaction.',
        'The running-balance chart uses paid history for the past, today (including overdue unpaid), and unpaid items for the future.',
      ]),
      _GuideSection('Category budgets', [
        'Set means that budget for that category was manually entered for that calendar month.',
        'Categories, Analytics, and the projection budget side rails share that month. Use ‹ › to move. You can go one month into the future.',
        'Projection From/To chips do not change the category month.',
        'A new month copies the latest earlier Sets the first time you open it. After that the months are independent.',
        'Clear Sets (use projection) empties this month so targets fall back to projection (if that setting is on). Re-copy previous month replaces this month’s Sets again.',
        'A Set amount overrides the projection total when "Use projection as default budget" is on.',
      ]),
      _GuideSection('Schedule', [
        'Under Plan in Combined or Projection mode. This is the list of projected series — not actual transactions.',
        'Add Income, Add Expense, or Add Savings. Filters: All / Income / Expense / Savings.',
        'Income — enter income on the schedule you receive it.',
        'Expense — enter expenses as you expect to pay them: monthly bills, spending estimates.',
        'Savings — planned "pay myself" outflow on a date. Budgeted savings that has to be accounted for, but is not living-cost spend.',
      ]),
      _GuideSection('Outlook', [
        'Under Plan in Combined or Projection mode. Shows projected income, expenses, savings, and net for each month over 3, 6, or 12 months, or a custom period of up to 12 months.',
      ]),
      _GuideSection('Transactions', [
        'Enter real transactions as they appear in your accounts.',
        'Allocate expenses to categories, track balances over time, '
            'then use Analytics and the dashboard to see where money goes.',
        'Copy, in a transaction’s ⋮ menu, opens the add dialog pre-filled with that transaction. Saving adds a new transaction and leaves the original unchanged.',
        'As you type a description, suggestions from descriptions you have used before appear, and a match is saved with the spelling you used before. Rename or merge descriptions in Settings → Descriptions.',
        'Use All / By month above the list to see one month at a time in compact rows, newest first, with that month’s income, expenses, savings, and net.',
      ]),
      _GuideSection('Actual templates', [
        'Save common actuals as templates (name, amount, category, account).',
        'Templates are form presets only — they never post automatically.',
        'On a wide window, quick-add chips appear in the Transactions side rail.',
        'Edit or delete a template from the Add Transaction dialog after you apply it.',
      ]),
      _GuideSection('Transfers', [
        'A transfer moves money between two accounts. It is not income and not an expense.',
        'Use Transfer when money actually moved (Checking → High Yield, Checking → Brokerage).',
        'Savings is a category for “I meant to set this aside.” Transfer is the movement. '
            'Use Savings on the transaction when you want it to count toward a savings budget; '
            'use Transfer when you only need the balances to change.',
      ]),
      _GuideSection('External accounts', [
        'Externals are counterparties outside this file’s net worth — brokerage, a kid’s '
            'account, a bank you don’t track here.',
        'You can have several, each with its own name. Archive instead of delete; the app '
            'always keeps at least one.',
        'Transfer Checking → an external lowers Checking only. The other way raises Checking '
            'only. Neither is income or expense, and externals do not appear on Accounts charts.',
        'Manage them on the Accounts screen. To keep a real balance in this file, add a '
            'normal asset or liability and transfer between tracked accounts instead.',
      ]),
      _GuideSection('Accounts', [
        'Set a starting balance when you create an account.',
        'Balances move with actual transactions over time — '
            'bank accounts go up, loans go down.',
        'On a wide window the side rail shows net worth, range change, top movers, and net transfers for external accounts.',
      ]),
      _GuideSection('Side rails', [
        'When the window is wide enough, a glance panel appears on the right for most screens.',
        'Rails show context such as next occurrences, top categories, net worth, or external transfer nets.',
        'Rails do not appear on Analytics, Tools, Settings, or Guide.',
        'The Categories and projection budget rails follow the same month as Categories / Analytics. The Actuals dashboard rail follows the dashboard range.',
      ]),
      _GuideSection('Cost nature (Fixed / Variable)', [
        'Projected income and expense series can be marked Fixed or Variable.',
        'This is classification only — it does not change paid, skipped, or balances.',
        'Show or hide the badges and related analytics in Settings.',
      ]),
      _GuideSection('Tools', [
        'Debt repayment and Savings / growth calculators are what-if tools only.',
        'They never create transactions, change balances, or write to the budget.',
        'Presets remember the last successful Calculate for convenience.',
      ]),
      _GuideSection('Import / Export CSV', [
        'On the import screen, data must be shown using comma separated values.',
        'date, account, description, category, type, amount, notes',
        'Standard example --> 2026-07-17,Credit Card,Amazon,Entertainment,Expense,500,party supplies',
        'Transfer example --> 2026-07-17,Checking > Credit Card,Paid CC,,transfer,500,june statement',
        'Untracked account example --> 2026-07-17,Checking > Untracked,Move to savings,,transfer,500,',
        'Notes may be left blank, category may be left blank for transfers; if transfer, show movement with ">" format is "from > to" ',
        '------',
        'Format',
        'Date = YYYY-MM-DD',
        'Account = An existing account from accounts screen or your Untracked account name',
        'Description = Write whatever you want',
        'Category = A category from your list of categories',
        'Type = Income / Expense / Transfer',
        'Amount = any number up to 2 decimal places. Do not include commas.',
        '     eg. 5000, 5000.0, and 5000.00 are okay; 5,000 is incorrect',
        'Notes = any additional info you want to include',
      ]),
      _GuideSection('Analytics', [
        'Budget — Budgets by Category shows your budget breakdown. Budget Performance shows marked paid or spent vs budget (depends on your App Mode). Unbudgeted spend is listed under the Total (not inside the Total bar).',
        'Category Budget History, on the Budget tab, compares spending with budget for each category over the 6 months up to the month you\'ve picked. It shows in Actuals and Combined mode. Near the top of this card, you can see the exact range, like 2026-07 – 2026-12.',
        'Monthly Budget History, on the Budget tab, shows spending against budget for the 6 months up to the month you\'ve picked. Use Budgeted only or Include savings to choose what it counts.',
        'Projected Expense Mix shows how your plan splits into Fixed, Variable, and Savings. It shows in Projection and Combined mode.',
        'Activity — Actual Spending by Category, Spending Detail (click a description to see its transactions), Description History, Category Trends over 6 months as Line / Stack / Table, Net Transfers, and Net Transfer History.',
        'Comparison — shows in Combined mode. Projected vs Actual vs Budget compares the selected month by category, plus a Total row. Zero actuals show as —. Projected vs Actual shows expense totals by month for the 6 months up to the month you\'ve picked.',
        'Budget Performance Total bar color can be customized via the ⋯ menu.',
        'Description History, on Analytics → Activity, shows spending by description month by month for one category or all categories, over the 3, 6 or 12 months up to the month you\'ve picked. The line under its title shows which months those are. Click a column header to sort by it. The bottom row shows the monthly totals.',
        'Use the Cards button at the top of each Analytics tab to show, hide, or drag cards to reorder them. Your choices stay saved after you close the app.',
      ]),
      _GuideSection('Categories', [
        'See spent or projected amounts against each category for the selected month.',
        'Set a budget on the category screen, or let projection fill the target when that setting is on.',
        'Depending on mode/settings, the bar reads as amount spent or amount marked paid so far that month, versus the monthly target.',
      ]),
      _GuideSection('Settings', [
        'Create or switch budgets, open a .db, or save as a copy.',
        'Change theme and color scheme.',
        'Change app mode, defaults, and display options.',
        'Import and export your data.',
        'Descriptions: search the descriptions you have used, then rename them or merge one into another. Merging updates your older transactions too.',
      ]),
      _GuideSection('Savings (projected)', [
        'Savings is a category kind, not a separate sidebar tab.',
        'On Schedule, use Add Savings. On an actual transaction, set Type to Savings.',
        'It still leaves the projection pile on that date.',
        'It is planned cash you keep — not living-cost spend.',
        'Analytics spending, Budget Performance Total, and spend charts exclude savings.',
        'Projected Expense Mix shows Fixed / Variable / Savings as parts of one bar.',
        'Use a Savings category funding target if you want to budget "pay myself \$X". '
            'The safety buffer is for an undated cushion; a savings series is for a dated transfer out of the pile.',
      ]),
      _GuideSection('Multi-projection?', [
        'Multiple accounts on the projection timeline has been considered and is still being analyzed.',
        'There are unintended side effects to putting accounts on the timeline without becoming full accounting software.',
        'As an example: Variable shared spend (groceries, gas) often has no stable home account. An account-free pile is the honest plan for those items.',
        'Keeping the timeline account-agnostic is a feature, not a bug.',
        'It keeps the core questions simple: "Will I/we make it to payday?" and "How much will I/we have on this date?"',
      ]),
      _GuideSection('Feedback', [
        'User feedback is critical and greatly appreciated.',
        'Email timechainrecords@protonmail.com with thoughts, concerns, a feature wishlist, or anything that felt unclear.',
      ]),
    ];
    final glossary = <_GlossaryEntry>[
      _GlossaryEntry('Set', [
        'Manual budget amount you enter for a category for a given month.',
      ]),
      _GlossaryEntry('Projection', [
        'Planned income/expense series expanded into occurrences by date.',
      ]),
      _GlossaryEntry('Target', [
        'Universal term for budget — whether it is Set or taken from projection.',
      ]),
      _GlossaryEntry('Safe to spend', [
        'Projected balance minus your safety buffer.',
      ]),
      _GlossaryEntry('Remaining', [
        'Unpaid projected flow still ahead in the current range.',
      ]),
      _GlossaryEntry('Skip', [
        'Ignore an occurrence in the plan without deleting the series.',
      ]),
      _GlossaryEntry('External / Untracked', [
        'An account that is outside of this budget file.',
      ]),
      _GlossaryEntry('Transfer', [
        'Actual movement between accounts (or Untracked). Excluded from income and expense totals.',
      ]),
      _GlossaryEntry('Occurrence', [
        'A single dated instance of a projected series (e.g. one rent payment on a specific day).',
      ]),
      _GlossaryEntry('Paid', [
        'Marks a projected occurrence as handled on the timeline. Does not create an actual transaction.',
      ]),
      _GlossaryEntry('Safety buffer', [
        'Amount held back from projected balance when calculating Safe to spend.',
      ]),
      _GlossaryEntry('Fixed / Variable', [
        'Cost nature on a projected series. Classification only — does not change paid, skipped, or balances.',
      ]),
      _GlossaryEntry('Actual template', [
        'Saved form preset for adding an actual transaction. Never posts automatically.',
      ]),
      _GlossaryEntry('Budget file', [
        'A .db file that holds one complete budget (accounts, categories, projections, actuals, settings).',
      ]),
      _GlossaryEntry('Library', [
        'Folder of budget files you can switch between. Separate from Open / Save As paths.',
      ]),
      _GlossaryEntry('Side rail', [
        'Glance panel that appears on the right when the window is wide. Hidden on Analytics, Tools, Settings, and Guide.',
      ]),
      _GlossaryEntry('Starting balance', [
        'Projection starting balance is used for the timeline. Account starting balances are separate and drive real account balances from actuals.',
      ]),
      _GlossaryEntry('Savings (category)', [
        'Planned outflow that funds savings or investing. Counts on the projection timeline, not as spending.',
      ]),
      _GlossaryEntry('Schedule', [
        'The Plan list of projected income, expense, and savings series.',
      ]),
      _GlossaryEntry('Plan', [
        'Forward-looking side of Combined mode: Projection timeline plus Schedule.',
      ]),
    ];

    final filteredGuide = guideSections
        .where((s) => _matchAny([s.title, ...s.lines]))
        .toList();
    final filteredGlossary = glossary
        .where((e) => _matchAny([e.term, ...e.definitions]))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
          child: Text(
            'Thank you for choosing Timechain',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 12, 32, 8),
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocusNode,
            onChanged: (v) {
              SessionViewState.helpSearch = v;
              setState(() => _query = v.trim().toLowerCase());
            },
            decoration: InputDecoration(
              hintText: 'Search guide & glossary…',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        SessionViewState.helpSearch = '';
                        setState(() => _query = '');
                      },
                    ),
              isDense: true,
              filled: true,
              fillColor: colors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.border),
              ),
            ),
          ),
        ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: colors.primary,
          unselectedLabelColor: colors.textSecondary,
          indicatorColor: colors.primary,
          tabs: const [
            Tab(text: 'User Guide'),
            Tab(text: 'Glossary'),
            Tab(text: 'About'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _ScrollBody(
                children: [
                  if (filteredGuide.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(
                        'No guide topics match “${_searchController.text.trim()}”',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    for (final s in filteredGuide) ...[
                      _Heading(s.title),
                      _Para(s.lines),
                    ],
                ],
              ),
              _ScrollBody(
                children: [
                  if (filteredGlossary.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(
                        'No glossary terms match “${_searchController.text.trim()}”',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    for (final e in filteredGlossary)
                      _Term(e.term, e.definitions),
                ],
              ),
              _ScrollBody(
                children: [
                  if (_query.isNotEmpty &&
                      !_matchAny([
                        'Timechain',
                        'Personal budget app for projections and actuals.',
                        'Why?',
                        'projection engine',
                        'How much do I have until payday',
                        'Core',
                        'Privacy',
                        'App structure',
                        'Timechainrecords@protonmail.com',
                        'Version $kAppVersion',
                      ]))
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Text(
                        'No About content matches “${_searchController.text.trim()}”',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else ...[
                    _Heading('Timechain'),
                    _Para([
                      'Desktop budgeting built around a forward cashflow timeline — projections and actuals, offline.',
                    ]),
                    const SizedBox(height: 8),
                    _Term('Why?', [
                      'The projection engine is the core of the app.',
                      'It was hard to find a tool that clearly answers: ',
                      '   "How much do I have until payday?" ',
                      '   "Can I make it to the end of the month?" ',
                      '   "How much can I save?"',
                      'Timechain was built for those questions.',
                    ]),
                    _Term('Core', [
                      'Privacy first — no subscription, no accounts, no sign-ups, '
                          'no web version, no bank linking.',
                      'All data stays with you on your device.',
                    ]),
                    _Term('App structure', [
                      'Two tools in one: a forward-looking projection engine, '
                          'and a past-looking spending analyzer.',
                      'Use Combined mode for the best of both.',
                    ]),
                    const SizedBox(height: 12),
                    Text(
                      'Timechainrecords@protonmail.com',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onLongPress: _onVersionLongPress,
                      child: Text(
                        'Version $kAppVersion',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuideSection {
  final String title;
  final List<String> lines;
  const _GuideSection(this.title, this.lines);
}

class _GlossaryEntry {
  final String term;
  final List<String> definitions;
  const _GlossaryEntry(this.term, this.definitions);
}

class _ScrollBody extends StatelessWidget {
  final List<Widget> children;
  const _ScrollBody({required this.children});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}

class _Para extends StatelessWidget {
  final List<String> lines;
  const _Para(this.lines);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: colors.textPrimary,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Text(lines[i], style: style),
          ],
        ],
      ),
    );
  }
}

class _Term extends StatelessWidget {
  final String term;
  final List<String> definitions;

  const _Term(this.term, this.definitions);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final defStyle = TextStyle(
      fontSize: 13,
      height: 1.4,
      color: colors.textSecondary,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            term,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < definitions.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Text(definitions[i], style: defStyle),
          ],
        ],
      ),
    );
  }
}

class _UnlockThemeDialog extends StatefulWidget {
  const _UnlockThemeDialog();

  @override
  State<_UnlockThemeDialog> createState() => _UnlockThemeDialogState();
}

class _UnlockThemeDialogState extends State<_UnlockThemeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      title: const Text('Unlock theme'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Code',
          hintText: 'Enter unlock code',
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}
