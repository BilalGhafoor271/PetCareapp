import 'package:flutter/widgets.dart';

import '../../core/routes.dart';
import 'screens/bill_screen.dart';
import 'screens/budget_screen.dart';
import 'screens/expense_screen.dart';
import 'screens/fund_screen.dart';

/// Money screens by route name (see core/routes.dart).
final Map<String, WidgetBuilder> moneyRoutes = {
  Routes.expense: (_) => const ExpenseScreen(),
  Routes.fund: (_) => const FundScreen(),
  Routes.budget: (_) => const BudgetScreen(),
  Routes.bill: (_) => const BillScreen(),
};
