import { useState } from 'react';
import { supabase } from '../lib/supabase';
import logo from '../assets/logo.svg';
import logoInverted from '../assets/invertedLogo.svg';

const ADMIN_FEATURES = [
    {
        title: 'Resolve Resident & Aide Support Tickets',
        description: 'Triage disputes, assign cases to support staff, log investigation notes, and close resolved issues.',
        icon: (
            <svg className="w-5 h-5 text-[#101828]" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
                <path strokeLinecap="round" strokeLinejoin="round" d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z" />
            </svg>
        ),
    },
    {
        title: 'Manage Aide Disbursements & Payroll',
        description: 'Review completed booking payouts, verify commission splits, and approve batch disbursements.',
        icon: (
            <svg className="w-5 h-5 text-[#101828]" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
                <path strokeLinecap="round" strokeLinejoin="round" d="M3 10h18M7 15h1m4 0h1m-7 4h12a3 3 0 003-3V8a3 3 0 00-3-3H6a3 3 0 00-3 3v8a3 3 0 003 3z" />
            </svg>
        ),
    },
];

const INVALID_CREDENTIALS_ERROR = {
    title: 'Invalid credentials',
    message: 'The username or password you entered is incorrect. Please try again.',
};

export default function LoginPage({ onLogin }) {
    const [username, setUsername] = useState('');
    const [password, setPassword] = useState('');
    const [showPassword, setShowPassword] = useState(false);
    const [isSubmitting, setIsSubmitting] = useState(false);
    const [authError, setAuthError] = useState(null);

    const HandleSubmit = async (e) => {
        e.preventDefault();
        if (isSubmitting) return;

        setAuthError(null);
        const form_contents = new FormData(e.currentTarget);
        const cleanUsername = String(form_contents.get('username') ?? '').trim();
        const rawPassword = String(form_contents.get('password') ?? '');

        if (!cleanUsername || !rawPassword) {
            setAuthError({
                title: 'Missing credentials',
                message: 'Please enter both your username and password.',
            });
            return;
        }

        setIsSubmitting(true);
        try {
            const user_lookup = await supabase.rpc('get_employee_login_email', {
                username: cleanUsername,
            });

            if (user_lookup.error || !user_lookup.data) {
                setAuthError(INVALID_CREDENTIALS_ERROR);
                return;
            }

            const { error } = await supabase.auth.signInWithPassword({
                email: user_lookup.data,
                password: rawPassword,
            });

            if (error) {
                setAuthError(INVALID_CREDENTIALS_ERROR);
                return;
            }

            onLogin();
        } catch {
            setAuthError({
                title: 'Unable to sign in',
                message: 'A connection error occurred while verifying your credentials. Please try again.',
            });
        } finally {
            setIsSubmitting(false);
        }
    };

    return (
        <div className='min-h-screen w-full bg-[#101828] text-slate-100 flex flex-col lg:flex-row'>
            <div className='hidden lg:flex lg:w-1/2 bg-yellow-500 border-r border-yellow-600 p-12 flex-col justify-between relative overflow-hidden'>
                <div className='absolute -top-32 -left-32 w-96 h-96 rounded-full bg-[radial-gradient(circle,rgba(255,255,255,0.28)_0%,transparent_70%)] pointer-events-none' />
                <div className='absolute -bottom-32 -right-32 w-96 h-96 rounded-full bg-[radial-gradient(circle,rgba(251,146,60,0.28)_0%,transparent_70%)] pointer-events-none' />

                <div className='h-16 overflow-hidden flex items-center z-10'>
                    <img src={logo} alt='Manong Logo' className='h-80 w-auto max-w-none -ml-10 object-contain' />
                </div>

                <div className='w-full max-w-2xl z-10 flex flex-col gap-8'>
                    <div className='flex flex-col gap-3'>
                        <h1 className='text-3xl xl:text-4xl 2xl:text-5xl font-extrabold tracking-tight leading-tight text-black'>
                            Operations &amp; Support Portal
                        </h1>
                        <p className='text-gray-900/85 text-base lg:text-lg leading-relaxed max-w-xl'>
                            Manage condo service operations, resolve resident and aide tickets, and oversee platform payouts in one place.
                        </p>
                    </div>

                    <div className='flex flex-col gap-4 max-w-xl'>
                        {ADMIN_FEATURES.map((feature) => (
                            <div
                                key={feature.title}
                                className='flex items-start gap-4 rounded-2xl bg-black/[0.06] border border-black/10 p-4 backdrop-blur-[2px]'
                            >
                                <div className='mt-0.5 flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-black/10'>
                                    {feature.icon}
                                </div>
                                <div className='flex flex-col gap-1'>
                                    <h2 className='text-base lg:text-lg font-bold text-black'>
                                        {feature.title}
                                    </h2>
                                    <p className='text-sm text-gray-900/85 leading-relaxed'>
                                        {feature.description}
                                    </p>
                                </div>
                            </div>
                        ))}
                    </div>
                </div>

                <div className='flex items-center gap-1.5 text-xs font-medium text-gray-900/75 z-10'>
                    <span>&copy; {new Date().getFullYear()}</span>
                    <span>Manong. All Rights Reserved.</span>
                </div>
            </div>

            {/* Right panel */}
            <div className='w-full lg:w-1/2 min-h-screen p-6 sm:p-12 flex flex-col items-center justify-center relative overflow-hidden bg-[#101828]'>
                <div className='absolute -top-40 -right-40 w-[30rem] h-[30rem] rounded-full bg-[radial-gradient(circle,rgba(240,177,0,0.10)_0%,transparent_68%)] pointer-events-none' />
                <div className='absolute -bottom-40 -left-40 w-[28rem] h-[28rem] rounded-full bg-[radial-gradient(circle,rgba(240,177,0,0.06)_0%,transparent_70%)] pointer-events-none' />
                <div
                    className='absolute inset-0 opacity-[0.04] pointer-events-none'
                    style={{
                        backgroundImage: 'radial-gradient(#F0B100 1px, transparent 1px)',
                        backgroundSize: '24px 24px',
                    }}
                />

                <div className='w-full max-w-md z-10 flex flex-col gap-6'>
                    <div className='lg:hidden h-12 overflow-hidden flex items-center'>
                        <img
                            src={logoInverted}
                            alt='Manong Logo'
                            className='h-60 w-auto max-w-none -ml-7 object-contain'
                        />
                    </div>

                    <div className='w-full rounded-2xl bg-slate-900/90 border border-slate-800 shadow-2xl shadow-black/40 overflow-hidden backdrop-blur-sm'>
                        <div className='h-1 w-full bg-gradient-to-r from-yellow-500 via-amber-400 to-yellow-500' />

                        <div className='p-8 sm:p-9 flex flex-col gap-6'>
                            <div className='flex flex-col gap-2'>
                                <div className='inline-flex items-center gap-2 self-start px-2.5 py-1 rounded-full bg-yellow-500/10 border border-yellow-500/20 text-[11px] font-semibold uppercase tracking-wider text-yellow-400'>
                                    <span className='h-1.5 w-1.5 rounded-full bg-yellow-400' />
                                    Admin Portal
                                </div>
                                <h2 className='text-2xl font-bold tracking-tight text-white mt-1'>
                                    Sign in
                                </h2>
                                <p className='text-sm text-slate-400'>
                                    Enter your administrator credentials to continue.
                                </p>
                            </div>

                            {authError && (
                                <div
                                    role='alert'
                                    aria-live='assertive'
                                    className='flex items-start gap-3 rounded-xl bg-red-500/10 border border-red-500/30 px-4 py-3 text-red-200'
                                >
                                    <svg
                                        className='w-5 h-5 text-red-400 shrink-0 mt-0.5'
                                        fill='none'
                                        viewBox='0 0 24 24'
                                        stroke='currentColor'
                                        strokeWidth={2}
                                    >
                                        <path
                                            strokeLinecap='round'
                                            strokeLinejoin='round'
                                            d='M12 9v2m0 4h.01M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z'
                                        />
                                    </svg>
                                    <div className='flex-1 text-xs leading-relaxed'>
                                        <p className='font-semibold text-red-300'>{authError.title}</p>
                                        <p className='text-red-200/90 mt-0.5'>{authError.message}</p>
                                    </div>
                                    <button
                                        type='button'
                                        onClick={() => setAuthError(null)}
                                        aria-label='Dismiss error notification'
                                        className='text-red-300/70 hover:text-red-200 transition-colors cursor-pointer'
                                    >
                                        <svg className='w-4 h-4' fill='none' viewBox='0 0 24 24' stroke='currentColor' strokeWidth={2}>
                                            <path strokeLinecap='round' strokeLinejoin='round' d='M6 18L18 6M6 6l12 12' />
                                        </svg>
                                    </button>
                                </div>
                            )}

                            <form onSubmit={HandleSubmit} className='flex flex-col gap-5'>
                                <div className='flex flex-col gap-2'>
                                    <label htmlFor='username' className='text-sm font-medium text-slate-200'>
                                        Username
                                    </label>
                                    <div className='relative'>
                                        <span className='absolute inset-y-0 left-0 flex items-center pl-3.5 text-slate-500 pointer-events-none'>
                                            <svg className='w-4 h-4' fill='none' viewBox='0 0 24 24' stroke='currentColor' strokeWidth={1.8}>
                                                <path strokeLinecap='round' strokeLinejoin='round' d='M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z' />
                                            </svg>
                                        </span>
                                        <input
                                            id='username'
                                            name='username'
                                            type='text'
                                            autoComplete='username'
                                            placeholder='Enter username'
                                            value={username}
                                            onChange={(e) => {
                                                setUsername(e.target.value);
                                                if (authError) setAuthError(null);
                                            }}
                                            className={`w-full pl-10 pr-4 py-2.5 rounded-lg bg-slate-800/90 border text-white placeholder-slate-500 focus:bg-slate-800 focus:outline-none focus:ring-1 transition-colors text-sm ${
                                                authError
                                                    ? 'border-red-500/60 focus:border-red-400 focus:ring-red-400'
                                                    : 'border-slate-700 focus:border-yellow-500 focus:ring-yellow-500'
                                            }`}
                                        />
                                    </div>
                                </div>

                                <div className='flex flex-col gap-2'>
                                    <label htmlFor='password' className='text-sm font-medium text-slate-200'>
                                        Password
                                    </label>
                                    <div className='relative'>
                                        <span className='absolute inset-y-0 left-0 flex items-center pl-3.5 text-slate-500 pointer-events-none'>
                                            <svg className='w-4 h-4' fill='none' viewBox='0 0 24 24' stroke='currentColor' strokeWidth={1.8}>
                                                <path strokeLinecap='round' strokeLinejoin='round' d='M12 15v2m-6 4h12a2 2 0 002-2v-6a2 2 0 00-2-2H6a2 2 0 00-2 2v6a2 2 0 002 2zm10-10V7a4 4 0 00-8 0v4h8z' />
                                            </svg>
                                        </span>
                                        <input
                                            id='password'
                                            name='password'
                                            type={showPassword ? 'text' : 'password'}
                                            autoComplete='current-password'
                                            placeholder='Enter password'
                                            value={password}
                                            onChange={(e) => {
                                                setPassword(e.target.value);
                                                if (authError) setAuthError(null);
                                            }}
                                            className={`w-full pl-10 pr-11 py-2.5 rounded-lg bg-slate-800/90 border text-white placeholder-slate-500 focus:bg-slate-800 focus:outline-none focus:ring-1 transition-colors text-sm ${
                                                authError
                                                    ? 'border-red-500/60 focus:border-red-400 focus:ring-red-400'
                                                    : 'border-slate-700 focus:border-yellow-500 focus:ring-yellow-500'
                                            }`}
                                        />
                                        <button
                                            type='button'
                                            onClick={() => setShowPassword((prev) => !prev)}
                                            aria-label={showPassword ? 'Hide password' : 'Show password'}
                                            className='absolute inset-y-0 right-0 flex items-center pr-3.5 text-slate-400 hover:text-yellow-400 transition-colors cursor-pointer'
                                        >
                                            {showPassword ? (
                                                <svg className='w-5 h-5' fill='none' viewBox='0 0 24 24' stroke='currentColor' strokeWidth={1.8}>
                                                    <path strokeLinecap='round' strokeLinejoin='round' d='M13.875 18.825A10.05 10.05 0 0112 19c-4.478 0-8.268-2.943-9.543-7a9.97 9.97 0 011.563-3.029m5.858.908a3 3 0 114.243 4.243M9.878 9.878l4.242 4.242M9.88 9.88l-3.29-3.29m7.532 7.532l3.29 3.29M3 3l3.59 3.59m0 0A9.953 9.953 0 0112 5c4.478 0 8.268 2.943 9.543 7a10.025 10.025 0 01-4.132 5.411m0 0L21 21' />
                                                </svg>
                                            ) : (
                                                <svg className='w-5 h-5' fill='none' viewBox='0 0 24 24' stroke='currentColor' strokeWidth={1.8}>
                                                    <path strokeLinecap='round' strokeLinejoin='round' d='M15 12a3 3 0 11-6 0 3 3 0 016 0z' />
                                                    <path strokeLinecap='round' strokeLinejoin='round' d='M2.458 12C3.732 7.943 7.523 5 12 5c4.478 0 8.268 2.943 9.542 7-1.274 4.057-5.064 7-9.542 7-4.477 0-8.268-2.943-9.542-7z' />
                                                </svg>
                                            )}
                                        </button>
                                    </div>
                                </div>

                                <button
                                    type='submit'
                                    disabled={isSubmitting}
                                    className='w-full py-2.5 px-4 mt-1 rounded-lg bg-yellow-500 hover:bg-yellow-400 active:bg-yellow-500 disabled:opacity-60 text-black font-semibold text-sm shadow-lg shadow-yellow-500/15 transition-all flex items-center justify-center gap-2 cursor-pointer'
                                >
                                    <span>{isSubmitting ? 'Signing in...' : 'Sign In'}</span>
                                    {!isSubmitting && (
                                        <svg className='w-4 h-4' fill='none' viewBox='0 0 24 24' stroke='currentColor' strokeWidth={2.2}>
                                            <path strokeLinecap='round' strokeLinejoin='round' d='M14 5l7 7m0 0l-7 7m7-7H3' />
                                        </svg>
                                    )}
                                </button>
                            </form>
                        </div>
                    </div>

                    <p className='text-center text-xs text-slate-500'>
                        Authorized personnel only
                    </p>
                </div>
            </div>
        </div>
    );
}