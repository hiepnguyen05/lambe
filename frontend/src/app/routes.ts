export const ROUTES = {
  PUBLIC: {
    HOME: '/',
    PRIVACY: '/privacy',
    TERMS: '/terms',
  },
  ADMIN: {
    LOGIN: '/admin/login',
    ACTIVATE: '/admin/activate',
    CHANGE_PASSWORD: '/admin/change-password',
    DASHBOARD: '/admin',
    CUSTOMERS: '/admin/customers',
    CATEGORIES: '/admin/categories',
    SERVICES: '/admin/services',
    PROVIDER_APPLICATIONS: '/admin/provider-applications',
    PROVIDER_APPLICATION_DETAIL: (id: string) => `/admin/provider-applications/${id}`,
    PROVIDERS: '/admin/providers',
    ORDERS: '/admin/orders',
    SERVICE_CHANGES: '/admin/provider-service-change-requests',
    VOUCHERS: '/admin/vouchers',
    PAYMENTS: '/admin/payments',
    INTERNAL_ACCOUNTS: '/admin/internal-accounts',
    AUDIT_LOGS: '/admin/audit-logs',
  },
} as const;

export function isAdminRoute(pathname: string): boolean {
  return pathname === ROUTES.ADMIN.DASHBOARD || pathname.startsWith(ROUTES.ADMIN.DASHBOARD + '/');
}

export function isPublicLegalRoute(pathname: string): boolean {
  return pathname === ROUTES.PUBLIC.PRIVACY || pathname === ROUTES.PUBLIC.TERMS;
}
