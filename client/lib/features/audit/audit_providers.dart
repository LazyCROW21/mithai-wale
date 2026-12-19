import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audit_state.dart';
import 'audit_viewmodel.dart';

final auditViewModelProvider =
    NotifierProvider<AuditViewModel, AuditState>(AuditViewModel.new);

