// ═══════════════════════════════════════════════════════════════════════════
// Homescreen — Final Fix | White background issue solved
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:right_routes/core/routes/all_routes.dart';
import '../../../../global_widgets/custom_navbar.dart';
import '../../../../utils/assets_manager.dart';

// ─── Model ───────────────────────────────────────────────────────────────────
class DraftRouteModel {
  final String name;
  final String date;
  final int stops;
  const DraftRouteModel({
    required this.name,
    required this.date,
    required this.stops,
  });
}

// ─── Controller ──────────────────────────────────────────────────────────────
class HomeController extends GetxController {
  final RxList<DraftRouteModel> draftRoutes = <DraftRouteModel>[
    const DraftRouteModel(
        name: 'Downtown Loop', date: 'Apr 28, 2026', stops: 12),
    const DraftRouteModel(
        name: 'Warehouse District', date: 'Apr 25, 2026', stops: 8),
    const DraftRouteModel(
        name: 'North Side Delivery', date: 'Apr 22, 2026', stops: 15),
  ].obs;
}

// ─── Screen ──────────────────────────────────────────────────────────────────
class Homescreen extends StatelessWidget {
  Homescreen({super.key});

  final HomeController _ctrl = Get.put(HomeController());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // ✅ KEY FIX 1: backgroundColor explicitly dark — white flash দূর হবে
      backgroundColor: const Color(0xFF0B1129),
      // ✅ KEY FIX 2: extendBody — body navbar এর নিচেও extend হবে
      extendBody: true,
      extendBodyBehindAppBar: true,
      bottomNavigationBar: const CustomNavbar(),

      body: Stack(
        children: [
          // ✅ KEY FIX 3: Positioned.fill — map image সম্পূর্ণ screen জুড়ে
          Positioned.fill(
            child: Image.asset(
              ImageManager.mapBackground,
              fit: BoxFit.cover,
            ),
          ),

          // ✅ KEY FIX 5: SingleChildScrollView with minHeight — content
          // যতই ছোট হোক, পুরো screen ভরাট থাকবে, সাদা দেখাবে না
          SizedBox.expand(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.of(context).size.height,
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 24.w,
                      right: 24.w,
                      // ✅ navbar height + extra padding
                      bottom: 90.h,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(height: 30.h),

                        // ── Logo ────────────────────────────────────────
                        Image.asset(
                          ImageManager.splashScreenLogo,
                          width: 180.w,
                          fit: BoxFit.contain,
                        ),

                        SizedBox(height: 24.h),

                        // ── YOUR ROUTES ──────────────────────────────────
                        Text(
                          'YOUR ROUTES',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 36.sp,
                            fontFamily: 'League Gothic',
                            fontWeight: FontWeight.w400,
                            letterSpacing: 1.8,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        SizedBox(height: 10.h),

                        // ── Subtitle ─────────────────────────────────────
                        Text(
                          'Start planning your next delivery route or view your recent routes below.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.78),
                            fontSize: 14.sp,
                            fontFamily: 'Lato',
                            fontWeight: FontWeight.w400,
                            height: 1.55,
                          ),
                        ),

                        SizedBox(height: 26.h),

                        // ── CREATE NEW ROUTE button ───────────────────────
                        GestureDetector(
                          onTap: () =>
                              Get.toNamed(AppRoutes.addPermitScreen),
                          // Get.toNamed(AppRoutes.addPermitScreen),
                          child: Container(
                            width: double.infinity,
                            height: 54.h,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF58434),
                              borderRadius: BorderRadius.circular(10.r),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SvgPicture.asset(
                                  'assets/icons/New-Route-white.svg',
                                  width: 20.w,
                                  height: 20.h,
                                  colorFilter: const ColorFilter.mode(
                                    Colors.white,
                                    BlendMode.srcIn,
                                  ),
                                ),
                                SizedBox(width: 10.w),
                                Text(
                                  'CREATE NEW ROUTE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22.sp,
                                    fontFamily: 'League Gothic',
                                    fontWeight: FontWeight.w400,
                                    letterSpacing: 2.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        SizedBox(height: 34.h),

                        // ── DRAFT ROUTES label ────────────────────────────
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'DRAFT ROUTES',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17.sp,
                              fontFamily: 'League Gothic',
                              fontWeight: FontWeight.w400,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ),

                        SizedBox(height: 10.h),

                        // ── Route Cards ───────────────────────────────────
                        Obx(
                              () => Column(
                            children: _ctrl.draftRoutes
                                .map((r) => _DraftRouteCard(route: r))
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Draft Route Card ─────────────────────────────────────────────────────────
class _DraftRouteCard extends StatelessWidget {
  final DraftRouteModel route;
  const _DraftRouteCard({required this.route});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1C40).withOpacity(0.70),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left — name + date
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                route.name,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15.sp,
                  fontFamily: 'Lato',
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                route.date,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.42),
                  fontSize: 12.sp,
                  fontFamily: 'Lato',
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),

          // Right — stops
          Text(
            '${route.stops} stops',
            style: TextStyle(
              color: Colors.white.withOpacity(0.50),
              fontSize: 12.sp,
              fontFamily: 'Lato',
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}