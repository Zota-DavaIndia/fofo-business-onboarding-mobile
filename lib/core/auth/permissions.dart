/// Permission strings sent by the backend in `GET /auth/me`.
/// Screens check these, never the user's role.
abstract final class Perm {
  static const leadsView = 'leads.view';
  static const leadsCreate = 'leads.create';
  static const leadsViewAll = 'leads.view_all';
  static const leadsUpdate = 'leads.update';
  static const leadsStatus = 'leads.status';
  static const leadsAssign = 'leads.assign';
  static const leadsCall = 'leads.call';
  static const visitsManage = 'visits.manage';
  static const onboardingView = 'onboarding.view';
  static const onboardingSubmit = 'onboarding.submit';
  static const onboardingVerifyPartner = 'onboarding.verify_partner';
  static const paymentsRecord = 'payments.record';
  static const dashboardView = 'dashboard.view';
  static const attendanceMark = 'attendance.mark';
  static const expensesClaim = 'expenses.claim';
  static const leaveApply = 'leave.apply';
  static const dayplanManage = 'dayplan.manage';
  static const ticketsRaise = 'tickets.raise';
  static const reportsView = 'reports.view';
}
