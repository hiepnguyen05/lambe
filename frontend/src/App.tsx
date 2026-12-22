import { lazy, Suspense } from 'react';
import {
  BrowserRouter as Router,
  Routes,
  Route,
  Navigate,
  useLocation,
} from 'react-router-dom';
import { LoaderCircle } from 'lucide-react';
import { isAdminRoute, ROUTES } from './app/routes';
import { ErrorBoundary } from './components/ui/ErrorBoundary';
import { LandingPage } from './features/landing/pages/LandingPage';

const AdminApp = lazy(() =>
  import('./features/admin/AdminApp').then((m) => ({ default: m.AdminApp }))
);
const LegalPolicyPage = lazy(() =>
  import('./features/landing/pages/LegalPolicyPage').then((m) => ({
    default: m.LegalPolicyPage,
  }))
);
const PublicNotFoundPage = lazy(() =>
  import('./features/landing/pages/PublicNotFoundPage').then((m) => ({
    default: m.PublicNotFoundPage,
  }))
);

function RouteLoadingFallback() {
  return (
    <div className="flex min-h-screen w-full items-center justify-center bg-slate-50 text-slate-500">
      <LoaderCircle className="mr-2 h-5 w-5 animate-spin text-[#0f766e]" />
      <span>Đang tải trang...</span>
    </div>
  );
}

function AppRouter() {
  const location = useLocation();

  if (isAdminRoute(location.pathname)) {
    return (
      <Suspense fallback={<RouteLoadingFallback />}>
        <AdminApp />
      </Suspense>
    );
  }

  return (
    <Suspense fallback={<RouteLoadingFallback />}>
      <Routes>
        <Route path={ROUTES.PUBLIC.HOME} element={<LandingPage />} />
        <Route
          path={ROUTES.PUBLIC.PRIVACY}
          element={<LegalPolicyPage documentKey="privacy" />}
        />
        <Route
          path={ROUTES.PUBLIC.TERMS}
          element={<LegalPolicyPage documentKey="terms" />}
        />
        <Route
          path="/provider/register"
          element={<Navigate to="/#tro-thanh-chuyen-gia" replace />}
        />
        <Route path="*" element={<PublicNotFoundPage />} />
      </Routes>
    </Suspense>
  );
}

function App() {
  return (
    <ErrorBoundary fallbackTitle="Ứng dụng gặp sự cố">
      <Router>
        <AppRouter />
      </Router>
    </ErrorBoundary>
  );
}

export default App;
