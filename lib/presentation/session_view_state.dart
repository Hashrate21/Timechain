/// View choices that are kept only while the app is open.
///
/// Screens are rebuilt when the user navigates away and back, which would
/// otherwise reset choices held in widget State. These values live in memory
/// for the app session only: nothing here is written to disk, preferences,
/// or the budget database, so every launch starts from the defaults below.
class SessionViewState {
  SessionViewState._();

  // Shared focus month across Analytics, Categories, Outlook, Transactions
  // (By month), and the projection budget side rail. Defaults to current month.
  static DateTime focusMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );

  // Analytics: which tab (index of AnalyticsTab).
  static int analyticsTab = 0;

  // Analytics > Activity: Actual Spending by Category.
  static int activitySpendView = 0; // index of CategoryView
  static String? activitySpendSelectedId;

  // Analytics > Activity: Spending detail.
  static bool detailDefaultsApplied = false;
  static String? detailMonthLabel;
  static String? detailLeftCatId;
  static String? detailRightCatId;
  static String? detailLeftSelected;
  static String? detailRightSelected;
  // Categories the user picked in Spending detail. Null = automatic default.
  // Kept across months until the app closes.
  static String? detailUserLeftCatId;
  static String? detailUserRightCatId;

  // Analytics > Activity: Net transfer history account.
  static String? transferHistId;

  // Analytics > Activity: Category Trends.
  static final Set<String> activityHiddenTrendIds = <String>{};
  static int activityTrendView = 0; // 0 line, 1 stack, 2 table

  // Analytics > Activity: Category budget history. Null until the user picks.
  static Set<String>? historySelectedIds;

  // Analytics > Activity: Description history.
  // Null until the user picks (starts on Spending detail's left category).
  // '__all__' means All categories.
  static String? descriptionHistoryCatId;
  static int descriptionHistoryLength = 6; // 3, 6, or 12
  static bool descriptionHistoryShowAll = false;
  // 'total', 'description', or 'month:<year>-<month>'.
  static String descriptionHistorySort = 'total';
  static bool descriptionHistorySortAscending = false;

  // Analytics > Budget.
  static int budgetView = 0; // index of CategoryView
  static String? budgetSelectedId;
  static final Set<String> budgetHiddenTrendIds = <String>{};
  static bool budgetedOnlyReview = false;

  // Categories: expanded category cards, by category id.
  static final Set<String> expandedCategoryIds = <String>{};

  // Accounts: External accounts section.
  static bool externalsExpanded = true;

  // Transactions.
  static String transactionsSearch = '';
  static String? transactionsAccountId;
  static int? transactionsTypeFilter; // index of TransactionType
  static bool transactionsSavingsFilter = false;
  static bool transactionsByMonth = false;

  // Plan (projected list).
  static String planSearch = '';
  static String? planCategoryId;
  static int? planCostNature; // index of CostNature
  static bool planShowEnded = false;
  static int planFilter = 0; // 0 all, 1 income, 2 expense, 3 savings

  // Plan side panel.
  static int planRailFilter = 0; // 0 all, 1 income, 2 expense, 3 savings

  // Projection.
  static String? projectionCategoryId;

  // Outlook.
  static int outlookLength =
      1; // 0 = 3 months, 1 = 6 months, 2 = 12 months, 3 = custom
  static DateTime? outlookCustomEndMonth;
  static final Set<String> outlookExpandedSections = <String>{};

  // Dashboards tab in every mode: 0 Projection, 1 Actuals, 2 Month.
  static int combinedDashboardTab = 0;

  // Month dashboard: expanded category rows, by category id.
  static final Set<String> monthDashboardExpandedIds = <String>{};

  // Calendar: 0 Grid, 1 Agenda.
  static int calendarView = 0;

  // Calendar: selected day for the session. Null when cleared or unset.
  static DateTime? calendarSelectedDay;
  static bool calendarHasSelection = false;

  // Calendar Agenda: collapsed weeks, keyed by displayed month (yyyy-MM).
  static final Map<String, Set<String>> calendarCollapsedWeeks =
      <String, Set<String>>{};

  // Actuals dashboard insight window.
  static int insightWindow = 0; // 0 month, 1 14 days, 2 30 days

  // Actuals dashboard: Net by month number of months (3, 6, or 12).
  static int netByMonthLength = 6;

  // Tools tab.
  static int toolsTab = 0;

  // Guide.
  static String helpSearch = '';
  static int helpTab = 0;
}
