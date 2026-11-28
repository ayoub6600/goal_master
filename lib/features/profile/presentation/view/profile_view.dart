import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:goal_master/features/location/presentation/manager/active_location_cubit.dart';
import 'package:goal_master/core/components/button_app.dart';
import 'package:goal_master/core/components/keys_values.dart';
import 'package:goal_master/core/components/page_wrapper.dart';
import 'package:goal_master/core/components/preference_utility.dart';
import 'package:goal_master/core/routing/route_utils.dart';
import 'package:goal_master/core/routing/routes_keys.dart';
import 'package:goal_master/core/services/service_locator.dart';
import 'package:goal_master/core/styles/app_colors.dart';
import 'package:goal_master/core/styles/app_text_styles.dart';
import 'package:goal_master/core/styles/assets.dart';
import 'package:goal_master/core/styles/spaces.dart';
import 'package:goal_master/features/balance/presentation/balance_cubit/balance_cubit.dart';
import 'package:goal_master/features/profile/data/repo/profile_repo.dart';
import 'package:goal_master/features/profile/data/repo/profile_repo_imp.dart';
import 'package:goal_master/features/profile/presentation/manager/profile_cubit/profile_cubit.dart';
import 'package:goal_master/features/profile/presentation/view/widgets/profile_header.dart';
import 'package:goal_master/features/profile/presentation/view/widgets/profile_item.dart';
import 'package:goal_master/features/support/support_repo.dart';

class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        // Once per visit, for the «خدمة العملاء» badge.
        SupportRepo().refreshUnread();
        return ProfileCubit(getIt.get<ProfileRepoImp>())..getProfile();
      },
      child: PageWrapper(
        title: "حسابي",
        allowBack: false,
        child: Column(
          children: [
            ProfileHeader(),
            HeightSpace(16.h),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Column(
                  //  spacing: 16.h,
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          Assets.imagesPngImageSetting2,
                          fit: BoxFit.cover,
                        ),
                        WidthSpace(16.w),
                        Text(
                          "إعدادات عامة",
                          style: AppTextStyles.font16Bold.copyWith(
                            color: AppColors.fontColor,
                          ),
                        ),
                      ],
                    ),
                    HeightSpace(8.h),
                    ProfileItem(
                      title: "تغيير معلوماتك الشخصية",
                      icon: Assets.imagesPngImageMagicpen,
                      onTap: () async {
                        final result =
                            await push(RoutesKeys.kUpdateProfile, context);

                        if (result == true) {
                          context.read<ProfileCubit>().getProfile();
                        }
                      },
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                    HeightSpace(8.h),
                    ProfileItem(
                      title: "شحن الرصيد",
                      icon: Assets.imagesPngImageWallet2,
                      onTap: () async {
                        final result = await push(RoutesKeys.kCard, context);
                        // لو الشاشة رجّعت true (بعد شحن/تحويل)، حدّث الرصيد هنا
                        if (result == true) {
                          context.read<BalanceCubit>().getBalance();
                        }
                      },
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                    HeightSpace(8.h),
                    ProfileItem(
                      title: "أصحابي وفرقي",
                      icon: Assets.imagesPngImageProfile,
                      onTap: () => push(RoutesKeys.kVoiceFriends, context),
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                    HeightSpace(8.h),
                    ProfileItem(
                      title: "تغيير كلمة المرور",
                      icon: Assets.imagesPngImageKey,
                      onTap: () {
                        push(RoutesKeys.kChangePassword, context);
                      },
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                    HeightSpace(8.h),
                    ValueListenableBuilder<int>(
                      valueListenable: SupportRepo.unread,
                      builder: (context, unread, _) => ProfileItem(
                        title: "خدمة العملاء",
                        icon: Assets.imagesPngImageSms,
                        badge: unread,
                        onTap: () => push(RoutesKeys.kSupportChat, context),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                    HeightSpace(8.h),
                    ProfileItem(
                      title: "اتصل بنا",
                      icon: Assets.imagesPngImageCallCalling,
                      onTap: () {
                        push(RoutesKeys.kContact, context);
                      },
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                    HeightSpace(8.h),
                    ProfileItem(
                      title: "خروج",
                      icon: Assets.imagesPngImageLogout,
                      onTap: () async {
                        showModalBottomSheet(
                          context: context,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.vertical(top: Radius.circular(16)),
                          ),
                          builder: (context) {
                            return Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    "تسجيل الخروج",
                                    style: AppTextStyles.font16Bold,
                                  ),
                                  HeightSpace(16.h),
                                  Text(
                                    "هل أنت متأكد أنك تريد تسجيل الخروج؟",
                                    style: AppTextStyles.font14Medium.copyWith(
                                      color: AppColors.fontColor,
                                    ),
                                  ),
                                  HeightSpace(16.h),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ButtonApp(
                                            text: "تسجيل الخروج",
                                            onTap: () async {
                                              // Read before the sheet closes:
                                              // the cubit lives above the
                                              // router, but this context is
                                              // about to be popped.
                                              final locationCubit = context
                                                  .read<ActiveLocationCubit>();
                                              Navigator.pop(
                                                  context); // Close the sheet
                                              await SharedPreferenceUtil
                                                  .clear();
                                              // Clearing storage is not
                                              // enough. The cubit and its
                                              // context-free projection still
                                              // hold this customer's city in
                                              // memory, and the next person to
                                              // sign in on this handset would
                                              // shop from it until their own
                                              // location finished loading —
                                              // the exact leak the account-
                                              // owned model exists to close.
                                              locationCubit.clearForSignOut();
                                              SharedPreferenceUtil.putString(
                                                  PrefKey.login, "false");
                                              go(RoutesKeys.kLogin, context);
                                            }),
                                      ),
                                      WidthSpace(16.w),
                                      Expanded(
                                        child: ButtonApp(
                                            textColor: Colors.white,
                                            backGround: Colors.red,
                                            text: "إلغاء",
                                            onTap: () {
                                              Navigator.pop(
                                                  context); // Close the sheet
                                            }),
                                      )
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                      child: SizedBox(),
                    ),
                    Container(
                      width: double.infinity,
                      color: Color(0xffDADEE3),
                      height: 1.h,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
