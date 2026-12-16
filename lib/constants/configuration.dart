

import 'environment.dart';

class Configuration {
  static String environment = Environment.dev;

  static const Map<String, String> projectIds = {
    Environment.dev: 'risksphere-dev',
    Environment.qa: 'risksphere-qa',
    Environment.prod: 'risksphere-prod',
  };

  static String get projectId => projectIds[environment]!;
}

// import 'environment.dart';
//
// class Configuration {
//   static String environment = Environment.dev;
//
//   static const Map<String, String> projectIds = {
//     Environment.dev: 'risksphere-dev',
//     Environment.prod: 'risksphere-prod',
//   };
//
//   static String get projectId => projectIds[environment]!;
// }
