import 'package:flutter/material.dart';

import '../../core/layout/responsive_layout.dart';
import 'views/audit_desktop_view.dart';
import 'views/audit_mobile_view.dart';
import 'views/audit_tablet_view.dart';

class AuditPage extends StatelessWidget {
  const AuditPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobile: AuditMobileView(),
      tablet: AuditTabletView(),
      desktop: AuditDesktopView(),
    );
  }
}
