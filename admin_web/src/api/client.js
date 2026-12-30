import axios from 'axios';

export const TOKEN_STORAGE_KEY = 'orderyar_admin_token';

const apiClient = axios.create({
  baseURL: import.meta.env.VITE_API_BASE_URL || 'http://localhost:8000/api/v1',
  headers: { 'Content-Type': 'application/json' },
  timeout: 15000,
});

apiClient.interceptors.request.use((config) => {
  const token = localStorage.getItem(TOKEN_STORAGE_KEY);
  if (token) {
    config.headers = config.headers || {};
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

apiClient.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error?.response?.status === 401) {
      const hasToken = Boolean(localStorage.getItem(TOKEN_STORAGE_KEY));
      if (hasToken && !error?.config?.url?.includes('/auth/login')) {
        window.dispatchEvent(new CustomEvent('orderyar:unauthorized'));
      }
    }
    return Promise.reject(error);
  }
);

export default apiClient;
