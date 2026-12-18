class ApiConfig {
  ApiConfig._();

  /// Base URL for BNX Mail SSO / Auth APIs.
  /// Configurable via VITE_AUTH_API_BASE_URL environment define with https://api.bnxmail.com as default.
  static const String _rawAuthBaseUrl = String.fromEnvironment(
    'VITE_AUTH_API_BASE_URL',
    defaultValue: 'https://api.bnxmail.com',
  );

  /// Normalized auth base URL without trailing slash.
  static String get authBaseUrl {
    var url = _rawAuthBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Builds a URI targeting the BNX Auth service.
  static Uri buildAuthUri(String endpoint) {
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    if (authBaseUrl.endsWith('/api') && cleanEndpoint.startsWith('/api/')) {
      return Uri.parse('$authBaseUrl${cleanEndpoint.substring(4)}');
    }
    return Uri.parse('$authBaseUrl$cleanEndpoint');
  }

  /// Endpoint to authenticate user with credentials.
  static const String loginEndpoint = '/api/auth/login';

  /// Endpoint to fetch current authenticated user profile.
  static const String currentUserEndpoint = '/api/users/me';

  /// Full URI for the login endpoint.
  static Uri get loginUri => buildAuthUri(loginEndpoint);

  /// Full URI for the current user endpoint.
  static Uri get currentUserUri => buildAuthUri(currentUserEndpoint);

  /// Base URL for the Bit Tool APIs (including Notifications).
  /// Configurable via VITE_API_BASE_URL environment define with https://api.bit-tool.com/api as default.
  static const String _rawBaseUrl = String.fromEnvironment(
    'VITE_API_BASE_URL',
    defaultValue: 'https://api.bit-tool.com/api',
  );

  /// Normalized base URL without trailing slash.
  static String get baseUrl {
    var url = _rawBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Normalizes an endpoint with baseUrl, ensuring `/api` prefix consistency without duplicates.
  static Uri buildUri(String endpoint) {
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    if (baseUrl.endsWith('/api')) {
      if (cleanEndpoint.startsWith('/api/')) {
        return Uri.parse('$baseUrl${cleanEndpoint.substring(4)}');
      }
      return Uri.parse('$baseUrl$cleanEndpoint');
    }
    if (!cleanEndpoint.startsWith('/api/') && cleanEndpoint != '/api') {
      return Uri.parse('$baseUrl/api$cleanEndpoint');
    }
    return Uri.parse('$baseUrl$cleanEndpoint');
  }

  /// Notifications endpoints
  static const String notificationsEndpoint = '/notifications';
  static String notificationReadEndpoint(String id) =>
      '/notifications/$id/read';
  static const String notificationsReadAllEndpoint =
      '/notifications/read-all';

  /// Full URI for the notifications endpoint.
  static Uri get notificationsUri => buildUri(notificationsEndpoint);

  /// Full URI for marking a single notification as read.
  static Uri notificationReadUri(String id) =>
      buildUri(notificationReadEndpoint(id));

  /// Full URI for marking all notifications as read.
  static Uri get notificationsReadAllUri =>
      buildUri(notificationsReadAllEndpoint);

  /// Support / Help & Support endpoints
  static const String supportFaqsEndpoint = '/support/faqs';
  static const String supportTicketsEndpoint = '/support/tickets';

  static Uri get supportFaqsUri => buildUri(supportFaqsEndpoint);
  static Uri get supportTicketsUri => buildUri(supportTicketsEndpoint);

  /// Base URL for the Contacts API.
  /// Configurable via VITE_CONTACT_API_BASE_URL environment define with https://api.bit-tool.com/api/contacts as default.
  static const String _rawContactBaseUrl = String.fromEnvironment(
    'VITE_CONTACT_API_BASE_URL',
    defaultValue: 'https://api.bit-tool.com/api/contacts',
  );

  /// Normalized contacts base URL without trailing slash.
  static String get contactBaseUrl {
    var url = _rawContactBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Builds a URI targeting the Contacts service.
  static Uri buildContactUri(
    String endpoint, [
    Map<String, dynamic>? queryParameters,
  ]) {
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final baseUri = Uri.parse('$contactBaseUrl$cleanEndpoint');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final sanitizedParams = <String, String>{};
      queryParameters.forEach((key, value) {
        if (value != null) {
          sanitizedParams[key] = value.toString();
        }
      });
      return baseUri.replace(queryParameters: sanitizedParams);
    }
    return baseUri;
  }

  /// Contacts endpoints
  static const String contactsGetEndpoint = '/get';
  static const String contactsGetAllEndpoint = '/get-all';
  static String contactGetByIdEndpoint(String id) => '/get/$id';
  static const String contactAddEndpoint = '/add';
  static String contactUpdateEndpoint(String id) => '/update/$id';
  static String contactDeleteEndpoint(String id) => '/delete/$id';

  /// Contacts URIs
  static Uri contactsGetUri([Map<String, dynamic>? queryParameters]) =>
      buildContactUri(contactsGetEndpoint, queryParameters);
  static Uri contactsGetAllUri([Map<String, dynamic>? queryParameters]) =>
      buildContactUri(contactsGetAllEndpoint, queryParameters);
  static Uri contactGetByIdUri(String id) =>
      buildContactUri(contactGetByIdEndpoint(id));
  static Uri get contactAddUri => buildContactUri(contactAddEndpoint);
  static Uri contactUpdateUri(String id) =>
      buildContactUri(contactUpdateEndpoint(id));
  static Uri contactDeleteUri(String id) =>
      buildContactUri(contactDeleteEndpoint(id));

  /// Notes endpoints
  static const String notesGetEndpoint = '';
  static String noteGetByIdEndpoint(String id) => '/$id';
  static const String noteCreateEndpoint = '/create';
  static String noteUpdateEndpoint(String id) => '/update/$id';
  static String noteDeleteEndpoint(String id) => '/delete/$id';

  /// Base URL for the Notes API.
  /// Configurable via VITE_NOTES_API_BASE_URL environment define with https://api.bit-tool.com/api/notes as default.
  static const String _rawNotesBaseUrl = String.fromEnvironment(
    'VITE_NOTES_API_BASE_URL',
    defaultValue: 'https://api.bit-tool.com/api/notes',
  );

  /// Normalized notes base URL without trailing slash.
  static String get notesBaseUrl {
    var url = _rawNotesBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Builds a URI targeting the Notes service.
  static Uri buildNotesUri(
    String endpoint, [
    Map<String, dynamic>? queryParameters,
  ]) {
    final cleanEndpoint = endpoint.isEmpty || endpoint == '/'
        ? ''
        : (endpoint.startsWith('/') ? endpoint : '/$endpoint');
    final baseUri = Uri.parse('$notesBaseUrl$cleanEndpoint');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final sanitizedParams = <String, String>{};
      queryParameters.forEach((key, value) {
        if (value != null) {
          sanitizedParams[key] = value.toString();
        }
      });
      return baseUri.replace(queryParameters: sanitizedParams);
    }
    return baseUri;
  }

  /// Notes URIs
  static Uri notesGetUri({bool allApps = true}) =>
      buildNotesUri(notesGetEndpoint, allApps ? {'allApps': 'true'} : null);
  static Uri noteGetByIdUri(String id) =>
      buildNotesUri(noteGetByIdEndpoint(id));
  static Uri get noteCreateUri => buildNotesUri(noteCreateEndpoint);
  static Uri noteUpdateUri(String id) =>
      buildNotesUri(noteUpdateEndpoint(id));
  static Uri noteDeleteUri(String id) =>
      buildNotesUri(noteDeleteEndpoint(id));

  /// Base URL for the Calendar API.
  /// Configurable via VITE_CALENDAR_API_BASE_URL environment define with https://api.bit-tool.com/api/calendar as default.
  static const String _rawCalendarBaseUrl = String.fromEnvironment(
    'VITE_CALENDAR_API_BASE_URL',
    defaultValue: 'https://api.bit-tool.com/api/calendar',
  );

  /// Normalized calendar base URL without trailing slash.
  static String get calendarBaseUrl {
    var url = _rawCalendarBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Builds a URI targeting the Calendar service.
  static Uri buildCalendarUri(
    String endpoint, [
    Map<String, dynamic>? queryParameters,
  ]) {
    final cleanEndpoint = endpoint.isEmpty || endpoint == '/'
        ? ''
        : (endpoint.startsWith('/') ? endpoint : '/$endpoint');
    final baseUri = Uri.parse('$calendarBaseUrl$cleanEndpoint');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final sanitizedParams = <String, String>{};
      queryParameters.forEach((key, value) {
        if (value != null) {
          sanitizedParams[key] = value.toString();
        }
      });
      return baseUri.replace(queryParameters: sanitizedParams);
    }
    return baseUri;
  }

  /// Calendar Categories URIs
  static Uri get calendarCategoriesUri => buildCalendarUri('/categories');
  static Uri get calendarCategoryCreateUri => buildCalendarUri('/categories');

  /// Calendar Events URIs
  static Uri calendarEventsMonthUri(int year, int month) =>
      buildCalendarUri('/events/month', {
        'year': year.toString(),
        'month': month.toString().padLeft(2, '0'),
      });
  static Uri get calendarEventCreateUri => buildCalendarUri('/events');
  static Uri calendarEventUpdateUri(String id) =>
      buildCalendarUri('/events/$id');
  static Uri calendarEventDeleteUri(String id) =>
      buildCalendarUri('/events/$id');

  /// Calendar Reminders URIs
  static Uri calendarRemindersUri(String date) =>
      buildCalendarUri('/reminders', {'date': date});
  static Uri get calendarReminderCreateUri => buildCalendarUri('/reminders');
  static Uri calendarReminderUpdateUri(String id) =>
      buildCalendarUri('/reminders/$id');
  static Uri calendarReminderCompleteUri(String id) =>
      buildCalendarUri('/reminders/$id/complete');
  static Uri calendarReminderDeleteUri(String id) =>
      buildCalendarUri('/reminders/$id');

  /// Calendar Date-linked Notes URIs
  static Uri calendarNotesUri(String date) =>
      buildCalendarUri('/notes', {'date': date});
  static Uri get calendarNoteCreateUri => buildCalendarUri('/notes');
  static Uri calendarNoteUpdateUri(String id) =>
      buildCalendarUri('/notes/$id');
  static Uri calendarNoteDeleteUri(String id) =>
      buildCalendarUri('/notes/$id');

  /// Calendar Search URI
  static Uri calendarSearchUri(String query) =>
      buildCalendarUri('/search', {'query': query});

  /// Base URL for the Calculator API.
  /// Configurable via VITE_CALCULATOR_API_BASE_URL environment define with https://api.bit-tool.com/api/calculator as default.
  static const String _rawCalculatorBaseUrl = String.fromEnvironment(
    'VITE_CALCULATOR_API_BASE_URL',
    defaultValue: 'https://api.bit-tool.com/api/calculator',
  );

  /// Normalized calculator base URL without trailing slash.
  static String get calculatorBaseUrl {
    var url = _rawCalculatorBaseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Builds a URI targeting the Calculator service.
  static Uri buildCalculatorUri(
    String endpoint, [
    Map<String, dynamic>? queryParameters,
  ]) {
    final cleanEndpoint = endpoint.isEmpty || endpoint == '/'
        ? ''
        : (endpoint.startsWith('/') ? endpoint : '/$endpoint');
    final baseUri = Uri.parse('$calculatorBaseUrl$cleanEndpoint');
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final sanitizedParams = <String, String>{};
      queryParameters.forEach((key, value) {
        if (value != null) {
          sanitizedParams[key] = value.toString();
        }
      });
      return baseUri.replace(queryParameters: sanitizedParams);
    }
    return baseUri;
  }

  /// Standard Calculator URIs
  static Uri get calculatorHistoryUri => buildCalculatorUri('/history');
  static Uri get calculatorHistoryAllUri => buildCalculatorUri('/history/all');
  static Uri get calculatorSessionsUri => buildCalculatorUri('/sessions');
  static Uri calculatorSessionUri(String id) =>
      buildCalculatorUri('/sessions/$id');
  static Uri calculatorSessionItemsUri(String sessionId) =>
      buildCalculatorUri('/sessions/$sessionId/items');

  /// Compare Mode URIs
  static Uri get calculatorCompareHistoryUri =>
      buildCalculatorUri('/compare/history');
  static Uri get calculatorCompareSessionsUri =>
      buildCalculatorUri('/compare/sessions');
  static Uri calculatorCompareSessionUri(String id) =>
      buildCalculatorUri('/compare/sessions/$id');
  static Uri calculatorCompareSessionItemsUri(String sessionId) =>
      buildCalculatorUri('/compare/sessions/$sessionId/items');
  static Uri calculatorCompareSessionItemUri(String sessionId, String itemId) =>
      buildCalculatorUri('/compare/sessions/$sessionId/items/$itemId');

  /// Standard request timeout.
  static const Duration requestTimeout = Duration(seconds: 15);
}
