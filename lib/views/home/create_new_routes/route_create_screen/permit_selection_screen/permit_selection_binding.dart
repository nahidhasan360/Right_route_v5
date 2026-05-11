// ═══════════════════════════════════════════════════════════════════════════
// permit_selection_binding.dart
// ═══════════════════════════════════════════════════════════════════════════
import 'package:get/get.dart';
import 'permit_selection_controller.dart';

class PermitSelectionBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<PermitSelectionController>(
          () => PermitSelectionController(),
      fenix: true,
    );
  }
}