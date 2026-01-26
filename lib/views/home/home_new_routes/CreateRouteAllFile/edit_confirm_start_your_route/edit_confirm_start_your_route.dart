import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'package:right_routes/utils/assets_manager.dart';
import 'package:right_routes/utils/colors.dart';
import 'edit_confirm_controller.dart';

class EditConfirmStartYourRoute extends StatelessWidget {
  const EditConfirmStartYourRoute({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(ConfirmRouteController());

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(ImageManager.mapBackground),
              fit: BoxFit.cover,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // LOGO
                Center(
                  child: Container(
                    width: 225,
                    height: 112,
                    decoration: BoxDecoration(
                      image: DecorationImage(
                        image: AssetImage(ImageManager.splashScreenLogo),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // SCROLLABLE CONTENT
                Expanded(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // HEADER
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Text(
                                  'CONFIRM YOUR ROUTE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 32,
                                    fontFamily: 'League Gothic',
                                    fontWeight: FontWeight.w400,
                                    height: 0.88,
                                    letterSpacing: 1.50,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                              RichText(
                                text: TextSpan(
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontFamily: 'Lato',
                                    fontWeight: FontWeight.w500,
                                    height: 1.44,
                                  ),
                                  children: [
                                    const TextSpan(
                                      text: 'Check your waypoints, edit as needed then click GO to start your route. ',
                                    ),
                                    WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child: GestureDetector(
                                        onTap: () {
                                          FocusScope.of(context).unfocus();
                                          showConfirmRouteInfoDialog(context);
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.only(left: 4),
                                          child: SvgPicture.asset(
                                            "assets/icons/Question-Box-gray.svg",
                                            width: 20,
                                            height: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],
                          ),
                        ),

                        // MAP SECTION with flutter_map
                        SizedBox(
                          width: double.infinity,
                          height: 280,
                          child: Stack(
                            children: [
                              // FlutterMap
                              Obx(() => FlutterMap(
                                mapController: controller.mapController,
                                options: MapOptions(
                                  initialCenter: controller.waypointPositions.isNotEmpty
                                      ? controller.waypointPositions.first
                                      : controller.currentLocation,
                                  initialZoom: controller.currentZoom.value,
                                  minZoom: 1,
                                  maxZoom: 18,
                                  onTap: (tapPosition, point) {
                                    if (controller.isAddPinMode.value) {
                                      controller.addPinAtLocation(point);
                                    }
                                  },
                                  onPositionChanged: (position, hasGesture) {
                                    if (hasGesture) {
                                      controller.currentZoom.value = position.zoom!;
                                    }
                                  },
                                ),
                                children: [
                                  // Tile Layer (OpenStreetMap)
                                  TileLayer(
                                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                    userAgentPackageName: 'com.rightroutes.app',
                                    maxZoom: 19,
                                  ),

                                  // Route Line
                                  if (controller.routeGeometry.isNotEmpty)
                                    PolylineLayer(
                                      polylines: [
                                        Polyline(
                                          points: controller.routeGeometry,
                                          color: const Color(0xFFFF6B35), // Orange
                                          strokeWidth: 5.0,
                                        ),
                                      ],
                                    ),

                                  // Waypoint Markers
                                  MarkerLayer(
                                    markers: List.generate(
                                      controller.waypointPositions.length,
                                          (index) {
                                        bool isSelected = controller.selectedPinIndex.value == index;
                                        return Marker(
                                          point: controller.waypointPositions[index],
                                          width: isSelected ? 50 : 40,
                                          height: isSelected ? 50 : 40,
                                          child: GestureDetector( // ✅ CORRECT - 'child' parameter
                                            onTap: () {
                                              controller.selectWaypoint(index);
                                            },
                                            child: Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                Icon(
                                                  Icons.location_on,
                                                  size: isSelected ? 50 : 40,
                                                  color: isSelected
                                                      ? Colors.red // Selected: RED
                                                      : const Color(0xFFFF6B35), // Normal: ORANGE
                                                ),
                                                Positioned(
                                                  top: isSelected ? 8 : 6,
                                                  child: Text(
                                                    '${index + 1}',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: isSelected ? 16 : 14,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              )),

                              // Zoom Controls
                              Positioned(
                                right: 10,
                                top: 10,
                                child: Column(
                                  children: [
                                    _buildZoomButton(Icons.add, () => controller.zoomIn()),
                                    const SizedBox(height: 8),
                                    _buildZoomButton(Icons.remove, () => controller.zoomOut()),
                                  ],
                                ),
                              ),

                              // Add Pin Mode Indicator
                              Positioned(
                                left: 10,
                                top: 10,
                                child: Obx(() => controller.isAddPinMode.value
                                    ? Container(
                                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withOpacity(0.9),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.touch_app, color: Colors.white, size: 16),
                                      SizedBox(width: 4.w),
                                      const Text(
                                        'Tap map to add',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                                    : const SizedBox.shrink()),
                              ),

                              // Loading Indicator
                              Obx(() => controller.isLoading.value
                                  ? Container(
                                color: Colors.black26,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: AppColors.orange,
                                  ),
                                ),
                              )
                                  : const SizedBox.shrink()),
                            ],
                          ),
                        ),

                        // CONTROLS
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: Column(
                            children: [
                              const SizedBox(height: 20),

                              // Button Row
                              Row(
                                children: [
                                  Obx(() => Text(
                                    controller.distance.value,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontFamily: 'Lato',
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )),
                                  const Spacer(),
                                  _buildAddPinButton(context, controller),
                                  SizedBox(width: 8.w),
                                  _buildDeleteButton(context, controller),
                                  SizedBox(width: 8.w),
                                  _buildUpdateButton(context, controller),
                                ],
                              ),
                              const SizedBox(height: 15),

                              // Route Name
                              Container(
                                width: double.infinity,
                                height: 57,
                                decoration: BoxDecoration(
                                  color: AppColors.medGray,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: TextField(
                                  controller: controller.routeNameController,
                                  onChanged: controller.updateRouteName,
                                  style: const TextStyle(
                                    color: Color(0xFFBFBFBF),
                                    fontSize: 18,
                                    fontFamily: 'Lato',
                                  ),
                                  cursorColor: AppColors.white,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 16,
                                    ),
                                    hintText: 'Name Your Route',
                                    hintStyle: TextStyle(
                                      color: Color(0xFF8A9CA8),
                                      fontSize: 18,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 15),

                              // Waypoints Header
                              Row(
                                children: [
                                  const Text(
                                    'Waypoints',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontFamily: 'Lato',
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => showWaypointsInfoDialog(context),
                                    child: SvgPicture.asset(
                                      "assets/icons/Question-Box-gray.svg",
                                      width: 20,
                                      height: 20,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 15),

                              // Waypoint List
                              Obx(() {
                                if (controller.waypoints.isEmpty) {
                                  return Text(
                                    'No waypoints added',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.5),
                                      fontSize: 16,
                                    ),
                                  );
                                }
                                return Column(
                                  children: List.generate(
                                    controller.waypoints.length,
                                        (index) {
                                      if (index >= controller.waypointControllers.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Column(
                                        children: [
                                          _buildWaypointItem(controller, index, context),
                                          _buildAddButton(controller, index, context),
                                        ],
                                      );
                                    },
                                  ),
                                );
                              }),

                              SizedBox(height: 12.h),

                              // GO Button
                              GestureDetector(
                                onTap: () {
                                  controller.navigateToDriveRoute();
                                  FocusScope.of(context).unfocus();
                                },
                                child: Container(
                                  width: double.infinity,
                                  height: 55,
                                  decoration: BoxDecoration(
                                    color: AppColors.orange,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      'GO',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontFamily: 'Bebas Neue',
                                        fontWeight: FontWeight.w400,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: 100.h),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(child: CustomNavbar()),
      ),
    );
  }

  Widget _buildZoomButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: Colors.black87, size: 24),
      ),
    );
  }

  Widget _buildAddPinButton(BuildContext context, ConfirmRouteController controller) {
    return Obx(() => GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        controller.toggleAddPinMode();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w),
        height: 24,
        decoration: BoxDecoration(
          color: controller.isAddPinMode.value ? Colors.green : AppColors.orange,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              controller.isAddPinMode.value ? Icons.check : Icons.add_location_alt,
              color: Colors.white,
              size: 14,
            ),
            SizedBox(width: 4.w),
            Text(
              controller.isAddPinMode.value ? 'Adding' : 'Add Pin',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    ));
  }

  Widget _buildDeleteButton(BuildContext context, ConfirmRouteController controller) {
    return Obx(() => GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        controller.deleteSelectedPin();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w),
        height: 24,
        decoration: BoxDecoration(
          color: controller.selectedPinIndex.value >= 0
              ? Colors.red
              : AppColors.orange,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.delete_outline, color: Colors.white, size: 14),
            SizedBox(width: 4.w),
            const Text(
              'Delete',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    ));
  }

  Widget _buildUpdateButton(BuildContext context, ConfirmRouteController controller) {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        controller.updateRoute();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w),
        height: 24,
        decoration: BoxDecoration(
          color: AppColors.orange,
          borderRadius: BorderRadius.circular(5),
        ),
        child: const Center(
          child: Text(
            'Update',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWaypointItem(
      ConfirmRouteController controller,
      int index,
      BuildContext context,
      ) {
    return Obx(() => GestureDetector(
      onTap: () => controller.selectWaypoint(index),
      child: Container(
        margin: const EdgeInsets.only(left: 30, right: 10, bottom: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          border: controller.selectedPinIndex.value == index
              ? Border.all(color: Colors.red, width: 2)
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: controller.selectedPinIndex.value == index
                      ? Colors.red.withOpacity(0.2)
                      : AppColors.medGray,
                  borderRadius: BorderRadius.circular(7),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: TextField(
                  controller: controller.waypointControllers[index],
                  onChanged: (v) => controller.updateWaypoint(index, v),
                  style: TextStyle(
                    color: controller.selectedPinIndex.value == index
                        ? Colors.red
                        : Colors.white,
                    fontSize: 16,
                    fontFamily: 'Lato',
                    fontWeight: controller.selectedPinIndex.value == index
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                  cursorColor: AppColors.white,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                FocusScope.of(context).unfocus();
                controller.selectWaypoint(index);
                controller.deleteSelectedWaypoint();
              },
              child: SvgPicture.asset(
                "assets/icons/Close-X-white.svg",
                width: 40,
                height: 40,
              ),
            ),
          ],
        ),
      ),
    ));
  }

  Widget _buildAddButton(
      ConfirmRouteController controller,
      int index,
      BuildContext context,
      ) {
    return Row(
      children: [
        GestureDetector(
          onTap: () {
            FocusScope.of(context).unfocus();
            controller.addWaypointAt(index);
          },
          child: SvgPicture.asset(
            "assets/icons/Check-Box-gray-white-border.svg",
            width: 24,
            height: 24,
          ),
        ),
        const SizedBox(width: 4),
        Container(width: 29, height: 2, color: AppColors.medGray),
        const SizedBox(width: 34),
      ],
    );
  }
}

// DIALOGS
void showConfirmRouteInfoDialog(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: true,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 60),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF4A4A4A),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SvgPicture.asset(
                  "assets/icons/Vector-hand.svg",
                  width: 24,
                  height: 24,
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: SvgPicture.asset(
                    "assets/icons/Close-X-Circle.svg",
                    width: 24,
                    height: 24,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontFamily: 'Lato',
                      fontWeight: FontWeight.w500,
                      height: 1.44,
                    ),
                    children: [
                      const TextSpan(text: 'Map shows your route waypoints.\n\n'),
                      const TextSpan(
                        text: 'Adding pins:\n',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(
                        text: 'Tap "Add Pin" button (turns green), then tap map to add waypoint.\n\n',
                      ),
                      const TextSpan(
                        text: 'Selecting pins:\n',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(
                        text: 'Tap a waypoint field below to select it (turns red on map).\n\n',
                      ),
                      const TextSpan(
                        text: 'Deleting pins:\n',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(
                        text: 'Select a waypoint, then tap "Delete" button.\n\n',
                      ),
                      const TextSpan(
                        text: 'Map controls:\n',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(
                        text: 'Drag to pan, pinch to zoom. Use +/- buttons for zoom.\n\n',
                      ),
                      const TextSpan(
                        text: 'Next step:\n',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(text: 'Click GO to start navigation.'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void showWaypointsInfoDialog(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: true,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 100),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF4A4A4A),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Icon(Icons.edit_location_alt, color: Colors.white, size: 24),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: SvgPicture.asset(
                    "assets/icons/Close-X-Circle.svg",
                    width: 24,
                    height: 24,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Tap field to select waypoint (pin turns red on map).\n'
                  'Tap "+" to add new waypoint between existing ones.\n'
                  'Tap "X" to remove waypoint.\n'
                  'Tap "Add Pin" then tap map to add waypoint.\n'
                  'Tap "Update" to refresh route after edits.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontFamily: 'Lato',
                fontWeight: FontWeight.w500,
                height: 1.44,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}