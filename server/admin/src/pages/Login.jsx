import React, { useState } from 'react'
import { Form, Input, Button, Card, Typography, Alert, Space } from 'antd'
import { UserOutlined, LockOutlined } from '@ant-design/icons'
import { useNavigate } from 'react-router-dom'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import LanguageSwitcher from '../components/LanguageSwitcher'
import BrandMark from '../components/BrandMark'
import { gradientBrand } from '../brand/tokens'

const { Title, Text } = Typography

export default function Login() {
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const navigate = useNavigate()
  const { t } = useTranslation()

  const onFinish = async (values) => {
    setLoading(true)
    setError('')
    try {
      const response = await client.post('/api/v1/auth/login', {
        email: values.email,
        password: values.password,
      })
      const { access_token, user } = response.data
      localStorage.setItem('ihc_token', access_token)
      localStorage.setItem('ihc_user', JSON.stringify(user || {}))
      navigate('/admin/')
    } catch (err) {
      const msg =
        err.response?.data?.detail ||
        err.response?.data?.message ||
        t('login.loginFailed')
      setError(msg)
    } finally {
      setLoading(false)
    }
  }

  return (
    <div
      style={{
        minHeight: '100vh',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        background: gradientBrand,
        position: 'relative',
      }}
    >
      <div style={{ position: 'absolute', top: 20, right: 24 }}>
        <LanguageSwitcher color="rgba(255,255,255,0.92)" />
      </div>

      <Card
        style={{
          width: 440,
          borderRadius: 16,
          boxShadow: '0 24px 70px rgba(0,0,0,0.28)',
          border: 'none',
        }}
        bodyStyle={{ padding: '44px 52px' }}
      >
        <Space direction="vertical" style={{ width: '100%', marginBottom: 32 }} align="center">
          <BrandMark size={64} radius={14} />
          <Title level={3} style={{ margin: 0 }}>
            {t('login.brand')}
          </Title>
          <Text type="secondary">{t('login.subtitle')}</Text>
        </Space>

        {error && (
          <Alert
            message={error}
            type="error"
            showIcon
            style={{ marginBottom: 24 }}
            closable
            onClose={() => setError('')}
          />
        )}

        <Form name="login" layout="vertical" onFinish={onFinish} autoComplete="off" size="large">
          <Form.Item
            name="email"
            label={t('login.email')}
            rules={[
              { required: true, message: t('login.emailRequired') },
              { type: 'email', message: t('login.emailInvalid') },
            ]}
          >
            <Input prefix={<UserOutlined />} placeholder={t('login.emailPlaceholder')} />
          </Form.Item>

          <Form.Item
            name="password"
            label={t('login.password')}
            rules={[{ required: true, message: t('login.passwordRequired') }]}
          >
            <Input.Password prefix={<LockOutlined />} placeholder={t('login.passwordPlaceholder')} />
          </Form.Item>

          <Form.Item style={{ marginBottom: 0 }}>
            <Button
              type="primary"
              htmlType="submit"
              block
              loading={loading}
              style={{
                height: 46,
                background: gradientBrand,
                border: 'none',
                fontWeight: 600,
              }}
            >
              {t('login.signIn')}
            </Button>
          </Form.Item>
        </Form>
      </Card>
    </div>
  )
}
