import { lazy, Suspense } from 'react';
import { Routes, Route, useLocation, Navigate } from 'react-router-dom';
import { LoaderCircle } from 'lucide-react';
import { ROUTES } from '../../app/routes';
import { AdminLayout } from './components/layout/AdminLayout';
import { AdminAuthProvider } from './hooks/auth/AdminAuthProvider';
import { useAdminAuth } from './hooks/auth/useAdminAuth';
import { DialogProvider } from '../../components/ui/DialogProvider';
import { ErrorBoundary } from '../../components/ui/ErrorBoundary';
import { canAccessFeature, type AdminFeature } from './auth/admin-permissions';
import { ForbiddenPage } from './components/system/ForbiddenPage';
import { NotFoundPage } from './components/system/NotFoundPage';

const AdminLoginScreen = lazy(() =>
  import('./components/AdminLoginScreen').then((m) => ({ default: m.AdminLoginScreen }))
);
const AdminCustomerList = lazy(() =>
  import('./components/customers/AdminCustomerList').then((m) => ({ default: m.AdminCustomerList }))
);
const AdminCategoryList = lazy(() =>
  import('./components/categories/AdminCategoryList').then((m) => ({ default: m.AdminCategoryList }))
);
const AdminServiceList = lazy(() =>
  import('./components/services/AdminServiceList').then((m) => ({ default: m.AdminServiceList }))
);
const AdminProviderApplicationList = lazy(() =>
  import('./components/provider-applications/AdminProviderApplicationList').then((m) => ({
    default: m.AdminProviderApplicationList,
  }))
);
const AdminProviderApplicationDetail = lazy(() =>
  import('./components/provider-applications/AdminProviderApplicationDetail').then((m) => ({
    default: m.AdminProviderApplicationDetail,
  }))
);
const AdminProviderList = lazy(() =>
  import('./components/providers/AdminProviderList').then((m) => ({ default: m.AdminProviderList }))
);
const AdminOrderOperations = lazy(() =>
  import('./components/orders/AdminOrderOperations').then((m) => ({ default: m.AdminOrderOperations }))
);
const AdminServiceChanges = lazy(() =>
  import('./components/service-changes/AdminServiceChanges').then((m) => ({ default: m.AdminServiceChanges }))
);
const AdminVouchers = lazy(() =>
  import('./components/vouchers/AdminVouchers').then((m) => ({ default: m.AdminVouchers }))
);
const AdminPaymentsPage = lazy(() =>
  import('./components/payments/AdminPaymentsPage').then((m) => ({
    default: m.AdminPaymentsPage,
  }))
);
const AdminInternalAdministration = lazy(() =>
  import('./components/internal/AdminInternalAdministration').then((m) => ({ default: m.AdminInternalAdministration }))
);
const AdminDashboard = lazy(() =>
  import('./components/dashboard/AdminDashboard').then((m) => ({ default: m.AdminDashboard }))
);
const AdminChangePasswordScreen = lazy(() =>
  import('./components/auth/AdminChangePasswordScreen').then((m) => ({ default: m.AdminChangePasswordScreen }))
);
const AdminActivateScreen = lazy(() =>
  import('./components/auth/AdminActivateScreen').then((m) => ({ default: m.AdminActivateScreen }))
);

function AdminPageLoading() {
  return (
    <div className="flex h-64 w-full items-center justify-center text-slate-500">
      <LoaderCircle className="mr-2 h-6 w-6 animate-spin text-teal-700" />
      <span>Đang tải nội dung...</span>
    </div>
  );
}

function FeatureRoute({ feature, children }: { feature: AdminFeature | AdminFeature[]; children: React.ReactNode }) {
  const { account } = useAdminAuth();
  const features = Array.isArray(feature) ? feature : [feature];
  return features.some((item) => canAccessFeature(account?.roles, item)) ? children : <ForbiddenPage />;
}

function AdminRoutesContent() {
  const location = useLocation();
  const { account, isAuthenticated, isInitializing } = useAdminAuth();
  const isLoginPage = location.pathname === ROUTES.ADMIN.LOGIN;
  const isActivationPage = location.pathname === ROUTES.ADMIN.ACTIVATE;

  if (isInitializing) {
    return (
      <div className="flex h-screen w-full items-center justify-center bg-slate-50">
        <div className="flex items-center text-slate-500">
          <LoaderCircle className="mr-2 h-5 w-5 animate-spin text-teal-700" />
          <span>Đang kiểm tra phiên đăng nhập...</span>
        </div>
      </div>
    );
  }

  if (isActivationPage) {
    return (
      <Suspense fallback={<AdminPageLoading />}>
        <AdminActivateScreen />
      </Suspense>
    );
  }

  if (isLoginPage) {
    if (isAuthenticated) {
      return (
        <Navigate
          to={account?.mustChangePassword ? ROUTES.ADMIN.CHANGE_PASSWORD : ROUTES.ADMIN.DASHBOARD}
          replace
        />
      );
    }
    return (
      <Suspense fallback={<AdminPageLoading />}>
        <Routes>
          <Route path={ROUTES.ADMIN.LOGIN} element={<AdminLoginScreen />} />
        </Routes>
      </Suspense>
    );
  }

  if (!isAuthenticated) {
    return <Navigate to={ROUTES.ADMIN.LOGIN} state={{ from: location }} replace />;
  }

  if (account?.mustChangePassword && location.pathname !== ROUTES.ADMIN.CHANGE_PASSWORD) {
    return <Navigate to={ROUTES.ADMIN.CHANGE_PASSWORD} replace />;
  }

  return (
    <AdminLayout>
      <ErrorBoundary fallbackTitle="Không thể tải trang quản trị">
        <Suspense fallback={<AdminPageLoading />}>
          <Routes>
            <Route path={ROUTES.ADMIN.DASHBOARD} element={<AdminDashboard />} />
            <Route path={ROUTES.ADMIN.CHANGE_PASSWORD} element={<AdminChangePasswordScreen />} />
            <Route
              path={ROUTES.ADMIN.CUSTOMERS}
              element={
                <FeatureRoute feature="customers">
                  <AdminCustomerList />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.CATEGORIES}
              element={
                <FeatureRoute feature="catalog">
                  <AdminCategoryList />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.SERVICES}
              element={
                <FeatureRoute feature="catalog">
                  <AdminServiceList />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.PROVIDER_APPLICATIONS}
              element={
                <FeatureRoute feature="providerApplications">
                  <AdminProviderApplicationList />
                </FeatureRoute>
              }
            />
            <Route
              path={`${ROUTES.ADMIN.PROVIDER_APPLICATIONS}/:id`}
              element={
                <FeatureRoute feature="providerApplications">
                  <AdminProviderApplicationDetail />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.PROVIDERS}
              element={
                <FeatureRoute feature="providers">
                  <AdminProviderList />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.ORDERS}
              element={
                <FeatureRoute feature="orders">
                  <AdminOrderOperations />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.SERVICE_CHANGES}
              element={
                <FeatureRoute feature="serviceChanges">
                  <AdminServiceChanges />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.VOUCHERS}
              element={
                <FeatureRoute feature="vouchers">
                  <AdminVouchers />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.PAYMENTS}
              element={
                <FeatureRoute feature="payments">
                  <AdminPaymentsPage />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.INTERNAL_ACCOUNTS}
              element={
                <FeatureRoute feature="internalAdministration">
                  <AdminInternalAdministration key="accounts" initialTab="accounts" />
                </FeatureRoute>
              }
            />
            <Route
              path={ROUTES.ADMIN.AUDIT_LOGS}
              element={
                <FeatureRoute feature="internalAdministration">
                  <AdminInternalAdministration key="audit" initialTab="audit" />
                </FeatureRoute>
              }
            />
            <Route path="/admin/beauticians" element={<Navigate to={ROUTES.ADMIN.PROVIDERS} replace />} />
            <Route path="*" element={<NotFoundPage />} />
          </Routes>
        </Suspense>
      </ErrorBoundary>
    </AdminLayout>
  );
}

export function AdminApp() {
  return (
    <DialogProvider>
      <AdminAuthProvider>
        <AdminRoutesContent />
      </AdminAuthProvider>
    </DialogProvider>
  );
}
