import '../../data/app_services.dart';
import 'ai_cloud.dart';

/// Whether Ask Petlee (the AI, via the ask-petlee Edge Function) can be reached right now.
bool aiReachable(AppServices app) => (app.cloud != null && app.chats.online) || AiCloud.faked;

/// What to tell the owner when Ask Petlee can't answer. SOS and First aid always work offline.
String aiProblemText(AiCloudProblem p) => switch (p) {
      AiCloudProblem.offline => 'Petlee needs internet for this. For an emergency, use SOS or First aid: they work offline.',
      AiCloudProblem.limit => "You've used today's Ask Petlee messages. It works again tomorrow. For an emergency, use SOS or First aid.",
      AiCloudProblem.busy => 'Petlee is busy right now. Try again in a minute. For an emergency, use SOS or First aid.',
      AiCloudProblem.signin => 'Log in again to use Ask Petlee. For an emergency, use SOS or First aid.',
      AiCloudProblem.failed => 'Something went wrong. Try again in a minute. For an emergency, use SOS or First aid.',
    };
