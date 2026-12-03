import { useEffect, useState } from 'react';
import { cx } from './lib/utils';
import LoginPage from './pages/LoginPage';
import SupportPage from './pages/SupportPage';
import PayrollPage from './pages/PayrollPage';
import { supabase } from './lib/supabase';
import logo from './assets/invertedLogo.svg';

// Shared SVG icons for the shell layout
const Icons = {
  Menu: () => (
      <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
        <line x1="3" y1="12" x2="21" y2="12"></line><line x1="3" y1="6" x2="21" y2="6"></line><line x1="3" y1="18" x2="21" y2="18"></line>
      </svg>
  ),
  Support: () => (
      <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
        <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"></path>
      </svg>
  ),
  Payroll: () => (
      <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
        <rect x="2" y="6" width="20" height="12" rx="2"></rect><circle cx="12" cy="12" r="2"></circle><path d="M6 12h.01M18 12h.01"></path>
      </svg>
  ),
  Logout: () => (
      <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
        <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"></path>
        <polyline points="16 17 21 12 16 7"></polyline>
        <line x1="21" y1="12" x2="9" y2="12"></line>
      </svg>
  ),
};

const NAV = [
  { group: 'Support', id: 'support', label: 'Cases and complaints', title: 'Support cases', icon: <Icons.Support /> },
  { group: 'Disbursement', id: 'payroll', label: 'Payroll periods', title: 'Payroll', icon: <Icons.Payroll /> },
];

function formatLastLogin(isoString) {
  if (!isoString) return 'Just now';
  const date = new Date(isoString);
  if (Number.isNaN(date.getTime())) return 'Just now';

  const now = new Date();
  const timeStr = date.toLocaleTimeString('en-US', {
    hour: '2-digit',
    minute: '2-digit',
  });

  const isSameDay = (a, b) =>
      a.getFullYear() === b.getFullYear() &&
      a.getMonth() === b.getMonth() &&
      a.getDate() === b.getDate();

  const yesterday = new Date(now);
  yesterday.setDate(now.getDate() - 1);

  if (isSameDay(date, now)) return `Today, ${timeStr}`;
  if (isSameDay(date, yesterday)) return `Yesterday, ${timeStr}`;

  const dateStr = date.toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
  });
  return `${dateStr}, ${timeStr}`;
}

export default function App() {
  const [session, setSession] = useState(null);
  const [userMetadata, setUserMetadata] = useState(null);
  const [lastLogin, setLastLogin] = useState(null);
  const [route, setRoute] = useState('support');
  const [sidebarOpen, setSidebarOpen] = useState(true);

  const syncEmployeeSession = async (activeSession, event = null) => {
    setSession(activeSession);
    setUserMetadata(activeSession?.user?.user_metadata ?? null);

    if (!activeSession?.user) {
      setLastLogin(null);
      return;
    }

    const userId = activeSession.user.id;
    const authSignInAt = activeSession.user.last_sign_in_at;

    if (event === 'SIGNED_IN') {
      const nowIso = new Date().toISOString();
      setLastLogin(nowIso);
      await supabase
          .from('adm_employees')
          .update({ last_login_date: nowIso })
          .eq('employee_id', userId);
      return;
    }

    const { data } = await supabase
        .from('adm_employees')
        .select('last_login_date')
        .eq('employee_id', userId)
        .maybeSingle();

    setLastLogin(data?.last_login_date || authSignInAt || null);
  };

  const SessionLogin = () => {
    supabase.auth.getSession().then(({ data: { session } }) => {
      syncEmployeeSession(session);
    });
  };

  const SessionLogout = async () => {
    const userId = session?.user?.id;
    if (userId) {
      await supabase
          .from('adm_employees')
          .update({ last_logout_date: new Date().toISOString() })
          .eq('employee_id', userId);
    }

    const { error } = await supabase.auth.signOut();
    if (error) return;
    setSession(null);
    setUserMetadata(null);
    setLastLogin(null);
  };

  useEffect(() => {
    SessionLogin();
    const { data: { subscription } } = supabase.auth.onAuthStateChange((event, currentSession) => {
      syncEmployeeSession(currentSession, event);
    });
    return () => subscription.unsubscribe();
  }, []);

  if (!session) {
    return <LoginPage onLogin={SessionLogin} />;
  }

  const page = NAV.find((n) => n.id === route);
  const displayName = userMetadata?.employee_name || 'Admin';

  return (
      <div className="flex min-h-screen bg-gray-100">
        {/* Sidebar */}
        {sidebarOpen && (
            <aside className="sticky top-0 flex h-screen w-72 shrink-0 flex-col bg-ink text-cream border-r border-ink/10 transition-all duration-300">

              {/* Logo Area */}
              <div className="flex h-[72px] shrink-0 items-center px-0 border-b border-cream/10">
                <div className="flex items-left gap-3 justify-start">
                  <img src={logo} alt="Logo" className="h-48 w-48" />
                </div>
              </div>

              {/* Navigation */}
              <nav className="flex-1 overflow-y-auto px-4 py-6">
                {NAV.map((n) => (
                    <div key={n.id} className="mb-6">
                      <p className="px-3 pb-2 text-xs font-semibold uppercase tracking-wider text-cream/40">
                        {n.group}
                      </p>
                      <button
                          onClick={() => setRoute(n.id)}
                          aria-current={route === n.id ? 'page' : undefined}
                          className={cx(
                              'flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm font-medium transition-colors',
                              route === n.id ? 'bg-brand text-ink shadow-sm' : 'text-cream/80 hover:bg-cream/10 hover:text-white'
                          )}
                      >
                  <span className={cx(route === n.id ? 'text-ink' : 'text-cream/50')}>
                    {n.icon}
                  </span>
                        {n.label}
                      </button>
                    </div>
                ))}
              </nav>

              {/* Sidebar Footer: User Info & Logout */}
              <div className="border-t border-cream/10 p-4">
                <div className="mb-4 px-2">
                  <p className="text-sm font-medium text-cream">{displayName}</p>
                  <p className="mt-0.5 text-xs text-cream/40">
                    Last login: {formatLastLogin(lastLogin)}
                  </p>
                </div>
                <button
                    onClick={SessionLogout}
                    className="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-left text-sm font-medium text-cream/80 transition-colors hover:bg-red-500/10 hover:text-red-400"
                >
              <span className="text-red-400/80">
                <Icons.Logout />
              </span>
                  Sign out
                </button>
              </div>
            </aside>
        )}

        {/* Main Content Area */}
        <main className="flex min-w-0 flex-1 flex-col">

          {/* Top Bar */}
          <header className="sticky top-0 z-10 flex h-[72px] items-center justify-between border-b border-yellow-600 bg-yellow-500 px-6 shadow-sm">
            <div className="flex items-center gap-4">
              <button
                  onClick={() => setSidebarOpen(!sidebarOpen)}
                  className="rounded-lg p-2 text-ink/80 hover:bg-black/10 hover:text-ink transition-colors"
                  aria-label="Toggle Sidebar"
              >
                <Icons.Menu />
              </button>
              <h1 className="text-xl font-semibold text-ink">{page.title}</h1>
            </div>

            {/* User Profile Section */}
            <div className="flex items-center gap-6">
              <div className="flex items-center gap-3 border-l border-ink/20 pl-6">
                <div className="flex h-10 w-10 items-center justify-center rounded-full bg-white/40 text-ink font-bold ring-1 ring-ink/10">
                  {displayName.charAt(0).toUpperCase()}
                </div>
                <div className="hidden flex-col md:flex">
                  <span className="text-sm font-semibold text-ink">{displayName}</span>
                  <span className="text-xs font-medium text-ink/70">Administrator</span>
                </div>
                <button
                    onClick={SessionLogout}
                    className="ml-3 rounded-lg border border-red-800/20 bg-red-50 px-3 py-1.5 text-xs font-semibold text-red-700 hover:bg-red-100 transition-colors"
                >
                  Logout
                </button>
              </div>
            </div>
          </header>

          {/* Page Content */}
          <div className="flex-1 p-6">
            {route === 'support' ? <SupportPage /> : <PayrollPage />}
          </div>
        </main>
      </div>
  );
}