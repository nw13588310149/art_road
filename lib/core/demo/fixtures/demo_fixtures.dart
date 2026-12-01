import 'admissions_fixtures.dart';
import '../demo_backend.dart';
import 'campus/campus_a_registry.dart';
import 'campus/campus_b_dorm.dart';
import 'campus/campus_b_org.dart';
import 'campus/campus_b_registry.dart';
import 'campus/teaching_overview_fixtures.dart';
import 'content_registry.dart';
import 'creative_hub_fixtures.dart';
import 'interaction_registry.dart';
import 'marking_artwork_fixtures.dart';
import 'marking_critique_fixtures.dart';
import 'marking_gallery_fixtures.dart';
import 'learning_issue_fixtures.dart';
import 'marking_study_fixtures.dart';
import 'platform_core_fixtures.dart';
import 'platform_core_real_name.dart';
import 'platform_core_wallet.dart';
import 'today/today_fixtures.dart';

/// 登记全部演示接口；在 main() 中、runApp 之前调用一次。
void registerDemoFixtures() {
  if (DemoBackend.isRegistered) {
    return;
  }
  final platform = DemoBackend.platform;
  final marking = DemoBackend.marking;

  registerPlatformCoreFixtures(platform);
  registerRealNameFixtures(platform);
  registerWalletFixtures(platform);
  registerAdmissionsFixtures(platform);
  registerContentFixtures(platform);
  registerCreativeHubFixtures(platform);
  registerInteractionFixtures(platform);
  registerCampusFixturesPartA(platform);
  registerCampusFixturesPartB(platform);
  registerCampusBOrg(platform);
  registerCampusBDorm(platform);
  registerTodayFixtures(platform);

  registerMarkingStudyFixtures(marking);
  registerLearningIssueFixtures(marking);
  registerMarkingCritiqueFixtures(marking);
  registerMarkingArtworkFixtures(marking);
  registerMarkingGalleryFixtures(marking);
  registerTeachingOverviewFixtures(marking);

  DemoBackend.markRegistered();
}
