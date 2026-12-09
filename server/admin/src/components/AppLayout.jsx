import React, { useState, useEffect } from 'react'
import { Layout, Menu, Button, Avatar, Space, Typography, theme } from 'antd'
import client from '../api/client'
import {
  DashboardOutlined,
  AudioOutlined,
  RobotOutlined,
  TeamOutlined,
  MobileOutlined,
  SettingOutlined,
  FileProtectOutlined,
  LogoutOutlined,
  UserOutlined,
} from '@ant-design/icons'
import { Outlet, useNavigate, useLocation } from 'react-router-dom'
import { useTranslation } from 'react-i18next'
import LanguageSwitcher from './LanguageSwitcher'
import BrandMark from './BrandMark'
import { gradientBrand } from '../brand/tokens'

const { Sider, Header, Content } = Layout
const { Text } = Typography

export default function AppLayout() {
  const [collapsed, setCollapsed] = useState(false)
  const navigate = useNavigate()
  const location = useLocation()
  const { token } = theme.useToken()
  const { t } = useTranslation()

  const [user, setUser] = useState(() => {
    try {
      return JSON.parse(localStorage.getItem('ihc_user') || '{}')
    } catch {
      return {}
    }
  })

  // Refresh the current user on mount so fields like is_admin are current (stale sessions could show the wrong menu)
  useEffect(() => {
    client.get('/api/v1/auth/me').then((res) => {
      if (res?.data) {
        setUser(res.data)
        localStorage.setItem('ihc_user', JSON.stringify(res.data))
      }
    }).catch(() => {})
  }, [])

  const accountItem = {
    key: '/admin/account',
    icon: <UserOutlined />,
    label: t('menu.account'),
  }

  // Regular users: recordings / devices / my account (own data, no admin features)
  // Admins additionally get dashboard / analysis overview / users / system settings
  const recordingsItem = { key: '/admin/recordings', icon: <AudioOutlined />, label: t('menu.recordings') }
  const devicesItem = { key: '/admin/devices', icon: <MobileOutlined />, label: t('menu.devices') }

  const menuItems = user.is_admin
    ? [
        { key: '/admin/', icon: <DashboardOutlined />, label: t('menu.dashboard') },
        recordingsItem,
        { key: '/admin/analysis', icon: <RobotOutlined />, label: t('menu.analysis') },
        { key: '/admin/users', icon: <TeamOutlined />, label: t('menu.users') },
        devicesItem,
        { key: '/admin/system', icon: <SettingOutlined />, label: t('menu.system') },
        { key: '/admin/legal', icon: <FileProtectOutlined />, label: t('menu.legal') },
        accountItem,
      ]
    : [recordingsItem, devicesItem, accountItem]

  const handleLogout = () => {
    localStorage.removeItem('ihc_token')
    localStorage.removeItem('ihc_user')
    navigate('/admin/login')
  }

  const defaultKey = user.is_admin ? '/admin/' : '/admin/recordings'

  const selectedKey = (() => {
    const path = location.pathname
    if (path === '/admin/' || path === '/admin') return defaultKey
    const match = menuItems.find((item) => item.key !== '/admin/' && path.startsWith(item.key))
    return match ? match.key : defaultKey
  })()

  const pageTitle = (() => {
    const item = menuItems.find((m) => m.key === selectedKey)
    return item ? item.label : t('header.title')
  })()

  return (
    <Layout style={{ minHeight: '100vh' }}>
      <Sider
        collapsible
        collapsed={collapsed}
        onCollapse={setCollapsed}
        style={{
          background: token.colorBgContainer,
          borderRight: `1px solid ${token.colorBorderSecondary}`,
        }}
      >
        <div
          style={{
            height: 64,
            display: 'flex',
            alignItems: 'center',
            justifyContent: collapsed ? 'center' : 'flex-start',
            gap: 10,
            padding: collapsed ? '0' : '0 20px',
            borderBottom: `1px solid ${token.colorBorderSecondary}`,
          }}
        >
          <BrandMark size={28} />
          {!collapsed && (
            <Text
              strong
              style={{ fontSize: 16, whiteSpace: 'nowrap', letterSpacing: 0.2 }}
            >
              Voice Capture
            </Text>
          )}
        </div>
        <Menu
          mode="inline"
          selectedKeys={[selectedKey]}
          style={{ border: 'none', marginTop: 8, padding: '0 8px' }}
          items={menuItems}
          onClick={({ key }) => navigate(key)}
        />
      </Sider>

      <Layout>
        <Header
          style={{
            background: token.colorBgContainer,
            borderBottom: `1px solid ${token.colorBorderSecondary}`,
            boxShadow: '0 1px 4px rgba(0,0,0,0.04)',
            padding: '0 24px',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
          }}
        >
          <Text strong style={{ fontSize: 18 }}>
            {pageTitle}
          </Text>
          <Space size={4}>
            <LanguageSwitcher />
            <Avatar
              icon={<UserOutlined />}
              style={{ background: gradientBrand, marginLeft: 8 }}
            />
            <Text style={{ marginRight: 4 }}>{user.username || user.email || 'Admin'}</Text>
            <Button type="text" icon={<LogoutOutlined />} onClick={handleLogout} danger>
              {t('header.logout')}
            </Button>
          </Space>
        </Header>

        <Content
          style={{
            margin: 24,
            padding: 24,
            background: token.colorBgLayout,
            minHeight: 'calc(100vh - 112px)',
          }}
        >
          <Outlet />
        </Content>
      </Layout>
    </Layout>
  )
}
