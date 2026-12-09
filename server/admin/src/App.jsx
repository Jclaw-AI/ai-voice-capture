import React from 'react'
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom'
import AppLayout from './components/AppLayout'
import Login from './pages/Login'
import Dashboard from './pages/Dashboard'
import Recordings from './pages/Recordings'
import Analysis from './pages/Analysis'
import Users from './pages/Users'
import Devices from './pages/Devices'
import System from './pages/System'
import Legal from './pages/Legal'
import Account from './pages/Account'

function isAdmin() {
  try {
    const user = JSON.parse(localStorage.getItem('ihc_user') || '{}')
    return user.is_admin === true
  } catch {
    return false
  }
}

function ProtectedRoute({ children }) {
  const token = localStorage.getItem('ihc_token')
  if (!token) {
    return <Navigate to="/admin/login" replace />
  }
  return children
}

// Admin-only pages (system, users, global stats); regular users are redirected to their recordings
function AdminRoute({ children }) {
  if (!isAdmin()) {
    return <Navigate to="/admin/recordings" replace />
  }
  return children
}

export default function App() {
  return (
    <BrowserRouter>
      <Routes>
        <Route path="/admin/login" element={<Login />} />
        <Route
          path="/admin/*"
          element={
            <ProtectedRoute>
              <AppLayout />
            </ProtectedRoute>
          }
        >
          {/* Admin only: global stats / analysis overview / users / system settings */}
          <Route index element={<AdminRoute><Dashboard /></AdminRoute>} />
          <Route path="analysis" element={<AdminRoute><Analysis /></AdminRoute>} />
          <Route path="users" element={<AdminRoute><Users /></AdminRoute>} />
          <Route path="system" element={<AdminRoute><System /></AdminRoute>} />
          <Route path="legal" element={<AdminRoute><Legal /></AdminRoute>} />
          {/* All signed-in users: own recordings / devices / account */}
          <Route path="recordings" element={<Recordings />} />
          <Route path="devices" element={<Devices />} />
          <Route path="account" element={<Account />} />
        </Route>
        <Route path="*" element={<Navigate to="/admin/" replace />} />
      </Routes>
    </BrowserRouter>
  )
}
