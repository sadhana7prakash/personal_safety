/// Barrel export for Member 4: AI Voice-Activated SOS Detection module.
///
/// Other team members only need:
/// `import 'package:personal_safety/src/voice_sos/voice_sos.dart';`
library;

export 'controllers/voice_sos_controller.dart';
export 'models/emergency_keyword.dart';
export 'models/sos_trigger_event.dart';
export 'models/voice_sos_settings.dart';
export 'models/voice_sos_state.dart';
export 'repositories/firebase_keyword_repository.dart';
export 'repositories/keyword_repository.dart';
export 'repositories/local_keyword_repository.dart';
export 'screens/sos_confirmation_screen.dart';
export 'screens/voice_sos_settings_screen.dart';
export 'services/phrase_matcher.dart';
export 'services/team_integration_bridge.dart';
export 'services/voice_sos_service.dart';
export 'theme/safety_theme.dart';
export 'widgets/keyword_tile.dart';
export 'widgets/listening_indicator.dart';
export 'widgets/voice_status_banner.dart';
