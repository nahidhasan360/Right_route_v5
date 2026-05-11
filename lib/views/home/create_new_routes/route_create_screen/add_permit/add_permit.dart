// ═══════════════════════════════════════════════════════════════════════════
// AddPermit Screen — Pixel Perfect match to screenshot
// ═══════════════════════════════════════════════════════════════════════════
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:right_routes/core/routes/all_routes.dart';
import '../../../../../global_widgets/custom_navbar.dart';
import '../../../../../utils/assets_manager.dart';

class AddPermit extends StatelessWidget {
  const AddPermit({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // ✅ Dark background — no white flash
      backgroundColor: const Color(0xFF0B1129),
      extendBody: true,
      extendBodyBehindAppBar: true,
      bottomNavigationBar: const CustomNavbar(),

      body: Stack(
        children: [
          // ── Full screen map background ──────────────────────────────────
          Positioned.fill(
            child: Image.asset(
              ImageManager.mapBackground,
              fit: BoxFit.cover,
            ),
          ),
          // ── Content ─────────────────────────────────────────────────────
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
                    padding: EdgeInsets.symmetric(horizontal: 32.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(height: 48.h),

                        // ── Logo ───────────────────────────────────────────
                        Image.asset(
                          ImageManager.splashScreenLogo,
                          width: 170.w,
                          fit: BoxFit.contain,
                        ),

                        SizedBox(height: 28.h),

                        // ── ROUTE MANAGEMENT title ─────────────────────────
                        Text(
                          'ROUTE MANAGEMENT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 32.sp,
                            fontFamily: 'League Gothic',
                            fontWeight: FontWeight.w400,
                            letterSpacing: 1.6,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        SizedBox(height: 32.h),

                        // ── ADD PERMIT button ──────────────────────────────
                        GestureDetector(
                          onTap: () {
                            Get.toNamed(AppRoutes.permitSelectionScreen);
                            // Navigate to permit form

                          },
                          child: Container(
                            width: double.infinity,
                            height: 54.h,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF48436),
                              borderRadius: BorderRadius.circular(10.r),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFF48436)
                                      .withOpacity(0.30),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SvgPicture.asset(
                                  'assets/icons/New-Route-white.svg',
                                  width: 22.w,
                                  height: 22.h,
                                  colorFilter: const ColorFilter.mode(
                                    Colors.white,
                                    BlendMode.srcIn,
                                  ),
                                ),
                                SizedBox(width: 12.w),
                                Text(
                                  'ADD PERMIT',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 26.sp,
                                    fontFamily: 'League Gothic',
                                    fontWeight: FontWeight.w400,
                                    letterSpacing: 2.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        SizedBox(height: 16.h),

                        // ── Subtitle ───────────────────────────────────────
                        Text(
                          'Create your first route to get started',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.80),
                            fontSize: 14.sp,
                            fontFamily: 'Lato',
                            fontWeight: FontWeight.w400,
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