// lib/widgets/customer_list.dart
import 'package:ezbiz/pages/userdetail.dart';
import 'package:ezbiz/HomeWidgets/cust_type.dart';
import 'package:ezbiz/helper/num_parse.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CustomerList extends StatelessWidget {
  final List<dynamic> users;
  final String searchName;
  final String? selectedArea;
  /// Tapping a customer starts a bill instead of an order (billing mode).
  final bool billMode;

  const CustomerList({
    Key? key,
    required this.users,
    required this.searchName,
    required this.selectedArea,
    this.billMode = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      // Always scrollable so pull-to-refresh works on a short list.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      itemCount: users.length,
      itemBuilder: (context, index) {
        final user = users[index];

        bool matchesName = user['cust_name']
            .toString()
            .toLowerCase()
            .contains(searchName.toLowerCase());
        bool matchesArea = (selectedArea == "All" ||
            user['cust_address'].toString().contains(selectedArea ?? ''));

        if (!(matchesArea && matchesName)) {
          return SizedBox.shrink();
        }

        return Container(
          margin: EdgeInsets.only(bottom: 15.h),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 15,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () async {
                final prefs = await SharedPreferences.getInstance();
                final compCode = prefs.getString('comp_code') ?? '';

                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => UserDetailsPage(
                      userData: user,
                      compCode: compCode,
                      custType: (user['cust_type'] ?? '').toString(),
                      billMode: billMode,
                    ),
                  ),
                );
              },
              child: Padding(
                padding: EdgeInsets.all(16.w),
                child: Row(
                  children: [
                    // Avatar with Gradient
                    Container(
                      width: 60.w,
                      height: 60.w,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF6C63FF),
                            Color(0xFF8B83FF),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0xFF6C63FF).withOpacity(0.3),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          initialOf(user['cust_name']),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 26.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 15.w),

                    // Customer Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            asText(user['cust_name']),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16.sp,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 6.h),
                          Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(4.w),
                                decoration: BoxDecoration(
                                  color: Color(0xFFEEEDFF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(
                                  Icons.location_on_rounded,
                                  size: 14.sp,
                                  color: Color(0xFF6C63FF),
                                ),
                              ),
                              SizedBox(width: 6.w),
                              Expanded(
                                child: Text(
                                  asText(user['cust_address']),
                                  style: TextStyle(
                                    fontSize: 13.sp,
                                    color: Colors.grey[600],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 4.h),
                          Row(
                            children: [
                              Container(
                                padding: EdgeInsets.all(4.w),
                                decoration: BoxDecoration(
                                  color: Color(0xFFEEEDFF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(
                                  Icons.phone_rounded,
                                  size: 14.sp,
                                  color: Color(0xFF6C63FF),
                                ),
                              ),
                              SizedBox(width: 6.w),
                              Text(
                                asText(user['cust_phone']),
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                          // Balance incl. bills not yet in the billing software (new servers).
                          if (user is Map && user.containsKey('display_balance'))
                            Padding(
                              padding: EdgeInsets.only(top: 4.h),
                              child: Text(
                                'Balance ₹${asDouble(user['display_balance']).toStringAsFixed(2)}',
                                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.w600, color: Colors.grey[800]),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Type Badge & Arrow
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CustTypeBox(custType: asText(user['cust_type'], fallback: 'R')),
                        SizedBox(height: 10.h),
                        Container(
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: Color(0xFFF8F9FE),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 16.sp,
                            color: Color(0xFF6C63FF),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
