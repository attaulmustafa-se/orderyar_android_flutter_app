/// Application-wide constants mirroring the FastAPI backend contract.
class AppConstants {
  const AppConstants._();

  static const String currencyCode = 'PKR';
  static const String roleCustomer = 'customer';
  static const String roleAdmin = 'admin';

  static const List<String> orderStatuses = <String>[
    'Pending',
    'Preparing',
    'Ready',
    'Completed',
  ];

  static const List<String> subscriptionPlans = <String>[
    'Basic',
    'Standard',
    'Premium',
  ];
}
