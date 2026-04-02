import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:right_routes/core/routes/all_routes.dart';
import 'package:right_routes/global_widgets/custom_navbar.dart';
import 'package:right_routes/utils/assets_manager.dart';
import 'package:right_routes/utils/colors.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'edit_confirm_controller.dart';

class EditConfirmStartYourRoute extends StatelessWidget {
  EditConfirmStartYourRoute({super.key});

  final ConfirmRouteController controller = Get.find<ConfirmRouteController>();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
      },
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
                // Logo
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
                SizedBox(height: 28),

                // Scrollable content
                Expanded(
                  child: SingleChildScrollView(
                    physics: BouncingScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 20),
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
                              SizedBox(height: 20),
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
                                    TextSpan(
                                      text:
                                          'Check your waypoints, edit as needed then click GO to start your route. ',
                                    ),
                                    WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child: GestureDetector(
                                        onTap: () {
                                          FocusScope.of(context).unfocus();
                                          showConfirmRouteInfoDialog(context);
                                        },
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.only(left: 4),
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
                              SizedBox(height: 20),
                            ],
                          ),
                        ),

                        // Map
                        SizedBox(
                          width: double.infinity,
                          height: 280,
                          child: Stack(
                            children: [
                              MapLibreMap(
                                styleString:
                                    'https://api.maptiler.com/maps/streets-v2/style.json?key=dHNKoVs9jL46w6oUpFt3',
                                initialCameraPosition: CameraPosition(
                                  target: controller.currentLocation,
                                  zoom: 11.0,
                                ),
                                onMapCreated: controller.onMapCreated,
                                onStyleLoadedCallback: controller.onStyleLoaded,
                                onCameraMove: controller.onCameraMove,
                                onMapClick: (point, latLng) {
                                  controller.onMapClick(latLng);
                                },
                                onMapLongClick: (point, latLng) {
                                  controller.onMapLongClick(latLng);
                                },
                                gestureRecognizers: <Factory<
                                    OneSequenceGestureRecognizer>>{
                                  Factory<OneSequenceGestureRecognizer>(
                                    () => EagerGestureRecognizer(),
                                  ),
                                },
                                myLocationEnabled: true,
                                myLocationTrackingMode:
                                    MyLocationTrackingMode.none,
                                compassEnabled: true,
                                rotateGesturesEnabled: true,
                                scrollGesturesEnabled: true,
                                tiltGesturesEnabled: true,
                                zoomGesturesEnabled: true,
                                doubleClickZoomEnabled: false,
                                minMaxZoomPreference:
                                    MinMaxZoomPreference(1, 20),
                              ),
                              // ── Route-loading indicator ──────────────────
                              Obx(() {
                                if (!controller.isRouteLoading.value) {
                                  return const SizedBox.shrink();
                                }
                                return Positioned(
                                  bottom: 10,
                                  left: 0,
                                  right: 0,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius:
                                            BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: const [
                                          SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Color(0xFFFF6B35),
                                            ),
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'Calculating route…',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontFamily: 'Lato',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                              // Zoom controls
                              Positioned(
                                right: 10,
                                top: 10,
                                child: Column(
                                  children: [
                                    _buildZoomButton(
                                        Icons.add, controller.zoomIn),
                                    SizedBox(height: 8),
                                    _buildZoomButton(
                                        Icons.remove, controller.zoomOut),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Controls below map
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(height: 16),

                              // Distance + buttons row
                              Row(
                                children: [
                                  Obx(
                                    () => Flexible(
                                      child: Text(
                                        controller.distance.value,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontFamily: 'Lato',
                                          fontWeight: FontWeight.w600,
                                          height: 2,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  _buildActionButton('Add Pin', () {
                                    FocusScope.of(context).unfocus();
                                    controller.addMapPin();
                                  }),
                                  SizedBox(width: 6),
                                  _buildActionButton('Delete Pin', () {
                                    FocusScope.of(context).unfocus();
                                    controller.deleteSelectedMapPin();
                                  }),
                                  SizedBox(width: 6),
                                  _buildActionButton('Update', () {
                                    FocusScope.of(context).unfocus();
                                    controller.updateRoute();
                                  }),
                                ],
                              ),
                              SizedBox(height: 15),

                              // Route name field
                              Container(
                                width: double.infinity,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: AppColors.medGray,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: TextField(
                                  controller: controller.routeNameController,
                                  onChanged: controller.updateRouteName,
                                  textAlign: TextAlign.start,
                                  textAlignVertical: TextAlignVertical.center,
                                  style: TextStyle(
                                    color: const Color(0xFFBFBFBF),
                                    fontSize: 18,
                                    fontFamily: 'Lato',
                                    fontWeight: FontWeight.w400,
                                    height: 1.56,
                                  ),
                                  cursorColor: AppColors.white,
                                  cursorHeight: 20,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) =>
                                      FocusScope.of(context).unfocus(),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 0),
                                    hintText: 'Name Your Route',
                                    hintStyle: TextStyle(
                                      color: Color(0xFF8A9CA8),
                                      fontSize: 18,
                                      fontFamily: 'Lato',
                                      fontWeight: FontWeight.w400,
                                      height: 1.56,
                                    ),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              SizedBox(height: 15),

                              // Waypoints header
                              Row(
                                children: [
                                  Text(
                                    'Waypoints',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontFamily: 'Lato',
                                      fontWeight: FontWeight.w700,
                                      height: 1.17,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () {
                                      FocusScope.of(context).unfocus();
                                      showWaypointsInfoDialog(context);
                                    },
                                    child: SvgPicture.asset(
                                      "assets/icons/Question-Box-gray.svg",
                                      width: 20,
                                      height: 20,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 12),

                              // Waypoint list
                              Obx(() {
                                if (controller.waypoints.isEmpty) {
                                  return Text(
                                    'No waypoints added',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.5),
                                      fontSize: 16,
                                    ),
                                  );
                                }

                                return Column(
                                  children: List.generate(
                                    controller.waypoints.length,
                                    (index) {
                                      if (index >=
                                          controller
                                              .waypointControllers.length) {
                                        return SizedBox.shrink();
                                      }
                                      return Column(
                                        children: [
                                          _buildWaypointItem(
                                              controller, index, context),
                                          _buildAddButton(
                                              controller, index, context),
                                        ],
                                      );
                                    },
                                  ),
                                );
                              }),

                              SizedBox(height: 16),

                              // GO button
                              GestureDetector(
                                onTap: () {
                                  FocusScope.of(context).unfocus();
                                  // Pass the confirmed waypoints + route name to navigation
                                  Get.toNamed(
                                    AppRoutes.driveRouteMap,
                                    arguments: {
                                      'routePoints': controller.waypointPositions,
                                      'routeName': controller.routeNameController.text,
                                    },
                                  );
                                },
                                child: Center(
                                  child: Container(
                                    width: double.infinity,
                                    height: 55,
                                    decoration: BoxDecoration(
                                      color: AppColors.orange,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Center(
                                      child: Text(
                                        'GO',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 24,
                                          fontFamily: 'Bebas Neue',
                                          fontWeight: FontWeight.w400,
                                          height: 1.17,
                                          letterSpacing: 2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              SizedBox(height: 20),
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
        bottomNavigationBar: CustomNavbar(),
      ),
    );
  }

  Widget _buildZoomButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          boxShadow: [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: Colors.black87, size: 22),
      ),
    );
  }

  Widget _buildActionButton(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.orange,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: 0.3,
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
    return Obx(
      () => GestureDetector(
        onTap: () => controller.selectWaypoint(index),
        child: Container(
          margin: EdgeInsets.only(left: 30, right: 10, bottom: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.medGray,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: TextField(
                    controller: controller.waypointControllers[index],
                    onChanged: (value) =>
                        controller.updateWaypoint(index, value),
                    textAlignVertical: TextAlignVertical.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontFamily: 'Lato',
                      fontWeight: FontWeight.w400,
                      height: 1.5,
                    ),
                    cursorColor: AppColors.white,
                    cursorHeight: 18,
                    textInputAction: TextInputAction.done,
                    maxLines: 1,
                    onSubmitted: (_) => FocusScope.of(context).unfocus(),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
              SizedBox(width: 6),
              GestureDetector(
                onTap: () {
                  FocusScope.of(context).unfocus();
                  controller.selectWaypoint(index);
                  controller.deleteSelectedWaypoint();
                },
                child: SvgPicture.asset(
                  "assets/icons/Close-X-white.svg",
                  width: 36,
                  height: 36,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddButton(
    ConfirmRouteController controller,
    int index,
    BuildContext context,
  ) {
    return Container(
      margin: EdgeInsets.only(bottom: 0),
      child: Row(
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
          SizedBox(width: 4),
          Container(width: 29, height: 2, color: AppColors.medGray),
          SizedBox(width: 34),
        ],
      ),
    );
  }
}

// ========== DIALOGS ==========
void showConfirmRouteInfoDialog(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: true,
    builder: (context) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding:
            EdgeInsets.only(top: 60, bottom: 100, left: 20, right: 20),
        child: Container(
          padding: EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Color(0xFF4A4A4A),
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
              SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontFamily: 'Lato',
                        fontWeight: FontWeight.w500,
                        height: 1.44,
                      ),
                      children: [
                        TextSpan(
                          text: 'Adding new pins: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              'Tap the Add Pin button to add a new pin at map center.\n',
                        ),
                        TextSpan(
                          text: 'Selecting pins: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              'Tap any pin on the map to select it. It will enlarge.\n',
                        ),
                        TextSpan(
                          text: 'Moving pins: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              'Press and hold a pin, then drag it to a new location.\n',
                        ),
                        TextSpan(
                          text: 'Deleting pins: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              'Select a pin, then tap the Delete Pin button.\n',
                        ),
                        TextSpan(
                          text: 'Manipulating the map: ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              'Drag with one finger to pan. Pinch to zoom in/out.\n',
                        ),
                        TextSpan(
                          text:
                              'Tap Update to refresh waypoints. Tap GO to start your route.',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

void showWaypointsInfoDialog(BuildContext context) {
  showDialog(
    context: context,
    barrierDismissible: true,
    builder: (context) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding:
            EdgeInsets.only(top: 60, bottom: 100, left: 20, right: 20),
        child: Container(
          padding: EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Color(0xFF4A4A4A),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    Icons.edit_location_alt,
                    color: Colors.white,
                    size: 24,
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
              SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    'Tap inside a field to select a waypoint.\n'
                    'Tap the "+" icon to add a field.\n'
                    'Tap the "X" icon to remove that waypoint.\n'
                    'Tap pins on map to select, then use Delete Pin button.\n'
                    'Drag pins on the map to reposition them.\n'
                    'Tap Update to refresh your route before clicking GO.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontFamily: 'Lato',
                      fontWeight: FontWeight.w500,
                      height: 1.44,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
