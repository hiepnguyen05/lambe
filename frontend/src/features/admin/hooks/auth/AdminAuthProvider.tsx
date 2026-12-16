import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import {
  apiRequest,
  refreshAdminSession,
  setAdminAccessToken,
} from '../../../../lib/api-client';
import type { AdminAccount } from '../../types/admin-auth.types';
import { AdminAuthContext } from './admin-auth.context';

export function AdminAuthProvider({ children }: { children: React.ReactNode }) {
  const queryClient = useQueryClient();
  const [token, setToken] = useState<string | null>(null);
  const [account, setAccount] = useState<AdminAccount | null>(null);
  const [isInitializing, setIsInitializing] = useState(true);

  useEffect(() => {
    const handleUnauthorized = () => {
      setAdminAccessToken(null);
      setToken(null);
      setAccount(null);
      queryClient.clear();
    };
    const handleTokenRefreshed = (event: Event) => {
      const nextToken = (event as CustomEvent<string>).detail;
      if (typeof nextToken === 'string' && nextToken) {
        setToken(nextToken);
      }
    };
    window.addEventListener('lambe:unauthorized', handleUnauthorized);
    window.addEventListener('lambe:token-refreshed', handleTokenRefreshed);
    return () => {
      window.removeEventListener('lambe:unauthorized', handleUnauthorized);
      window.removeEventListener('lambe:token-refreshed', handleTokenRefreshed);
    };
  }, [queryClient]);

  useEffect(() => {
    let mounted = true;
    const restoreSession = async () => {
      try {
        const session = await refreshAdminSession();
        if (mounted) {
          setToken(session.accessToken);
          setAccount(session.account as AdminAccount);
        }
      } catch {
        if (mounted) {
          setAdminAccessToken(null);
          setToken(null);
          setAccount(null);
        }
      } finally {
        if (mounted) setIsInitializing(false);
      }
    };
    void restoreSession();
    return () => {
      mounted = false;
    };
  }, []);

  const login = useCallback((newToken: string, accountData: AdminAccount) => {
    setAdminAccessToken(newToken);
    setToken(newToken);
    setAccount(accountData);
  }, []);

  const logout = useCallback(async () => {
    if (token) {
      try {
        await apiRequest('/admin/auth/logout', { method: 'POST' });
      } catch {
        // Ignore errors on logout
      }
    }
    setAdminAccessToken(null);
    setToken(null);
    setAccount(null);
    queryClient.clear();
  }, [queryClient, token]);

  const contextValue = useMemo(
    () => ({
      token,
      account,
      isInitializing,
      isAuthenticated: Boolean(token && account),
      login,
      logout,
    }),
    [token, account, isInitializing, login, logout],
  );

  return (
    <AdminAuthContext.Provider value={contextValue}>
      {children}
    </AdminAuthContext.Provider>
  );
}
