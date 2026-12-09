import React, { useEffect, useState } from 'react'
import {
  Card,
  Form,
  Input,
  Button,
  Typography,
  Row,
  Col,
  Tag,
  message,
  Space,
  Spin,
} from 'antd'
import { UserOutlined, LockOutlined, CrownOutlined } from '@ant-design/icons'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import { colors } from '../brand/tokens'

const { Title, Text, Paragraph } = Typography

const PLAN_COLOR = {
  free: 'default',
  pro: 'blue',
  enterprise: 'gold',
}

function readLocalUser() {
  try {
    return JSON.parse(localStorage.getItem('ihc_user') || '{}')
  } catch {
    return {}
  }
}

export default function Account() {
  const { t } = useTranslation()
  const [user, setUser] = useState(() => readLocalUser())
  const [loading, setLoading] = useState(true)
  const [savingProfile, setSavingProfile] = useState(false)
  const [savingPassword, setSavingPassword] = useState(false)

  const [profileForm] = Form.useForm()
  const [passwordForm] = Form.useForm()

  const planLabel = (plan) => t(`plans.${plan}`, { defaultValue: plan || 'free' })

  useEffect(() => {
    let active = true
    ;(async () => {
      try {
        const res = await client.get('/api/v1/auth/me')
        if (!active) return
        setUser(res.data)
        localStorage.setItem('ihc_user', JSON.stringify(res.data))
        profileForm.setFieldsValue({ username: res.data.username || '' })
      } catch {
        const local = readLocalUser()
        if (!active) return
        if (local && local.email) {
          setUser(local)
          profileForm.setFieldsValue({ username: local.username || '' })
        } else {
          message.error(t('account.loadFailed'))
        }
      } finally {
        if (active) setLoading(false)
      }
    })()
    return () => {
      active = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const onSaveProfile = async (values) => {
    setSavingProfile(true)
    try {
      const res = await client.patch('/api/v1/auth/me', {
        username: values.username,
      })
      setUser(res.data)
      localStorage.setItem('ihc_user', JSON.stringify(res.data))
      profileForm.setFieldsValue({ username: res.data.username || '' })
      message.success(t('account.profileSaved'))
    } catch (err) {
      message.error(err?.response?.data?.detail || t('account.loadFailed'))
    } finally {
      setSavingProfile(false)
    }
  }

  const onChangePassword = async (values) => {
    if (values.newPassword !== values.confirmPassword) {
      message.error(t('account.passwordMismatch'))
      return
    }
    if (!values.newPassword || values.newPassword.length < 6) {
      message.error(t('account.passwordTooShort'))
      return
    }
    setSavingPassword(true)
    try {
      await client.post('/api/v1/auth/change-password', {
        old_password: values.currentPassword,
        new_password: values.newPassword,
      })
      message.success(t('account.passwordChanged'))
      passwordForm.resetFields()
    } catch (err) {
      message.error(err?.response?.data?.detail || t('account.passwordTooShort'))
    } finally {
      setSavingPassword(false)
    }
  }

  if (loading) {
    return (
      <div style={{ display: 'flex', justifyContent: 'center', padding: 48 }}>
        <Spin />
      </div>
    )
  }

  return (
    <div>
      <Row style={{ marginBottom: 16 }}>
        <Col>
          <Title level={4} style={{ margin: 0 }}>
            {t('account.title')}
          </Title>
        </Col>
      </Row>

      <Row gutter={[16, 16]}>
        <Col xs={24} lg={12}>
          <Card
            title={
              <Space>
                <UserOutlined style={{ color: colors.brand }} />
                {t('account.profile')}
              </Space>
            }
          >
            <Form layout="vertical" form={profileForm} onFinish={onSaveProfile}>
              <Form.Item label={t('account.email')}>
                <Input value={user.email || ''} disabled />
                <Text type="secondary" style={{ fontSize: 12 }}>
                  {t('account.emailReadonly')}
                </Text>
              </Form.Item>
              <Form.Item
                label={t('account.username')}
                name="username"
                rules={[{ required: true, whitespace: true, message: t('account.username') }]}
              >
                <Input maxLength={64} />
              </Form.Item>
              <Form.Item style={{ marginBottom: 0 }}>
                <Button type="primary" htmlType="submit" loading={savingProfile}>
                  {t('account.save')}
                </Button>
              </Form.Item>
            </Form>
          </Card>
        </Col>

        <Col xs={24} lg={12}>
          <Card
            title={
              <Space>
                <LockOutlined style={{ color: colors.brand }} />
                {t('account.changePassword')}
              </Space>
            }
          >
            <Form layout="vertical" form={passwordForm} onFinish={onChangePassword}>
              <Form.Item
                label={t('account.currentPassword')}
                name="currentPassword"
                rules={[{ required: true, message: t('account.currentPassword') }]}
              >
                <Input.Password autoComplete="current-password" />
              </Form.Item>
              <Form.Item
                label={t('account.newPassword')}
                name="newPassword"
                rules={[
                  { required: true, message: t('account.newPassword') },
                  { min: 6, message: t('account.passwordTooShort') },
                ]}
              >
                <Input.Password autoComplete="new-password" />
              </Form.Item>
              <Form.Item
                label={t('account.confirmPassword')}
                name="confirmPassword"
                dependencies={['newPassword']}
                rules={[
                  { required: true, message: t('account.confirmPassword') },
                  ({ getFieldValue }) => ({
                    validator(_, value) {
                      if (!value || getFieldValue('newPassword') === value) {
                        return Promise.resolve()
                      }
                      return Promise.reject(new Error(t('account.passwordMismatch')))
                    },
                  }),
                ]}
              >
                <Input.Password autoComplete="new-password" />
              </Form.Item>
              <Form.Item style={{ marginBottom: 0 }}>
                <Button type="primary" htmlType="submit" loading={savingPassword}>
                  {t('account.save')}
                </Button>
              </Form.Item>
            </Form>
          </Card>
        </Col>

        <Col xs={24}>
          <Card
            title={
              <Space>
                <CrownOutlined style={{ color: colors.brand }} />
                {t('account.subscription')}
              </Space>
            }
          >
            <Space direction="vertical" size="small">
              <Space>
                <Text strong>{t('account.currentPlan')}:</Text>
                <Tag color={PLAN_COLOR[user.plan] || 'default'}>
                  {planLabel(user.plan)}
                </Tag>
              </Space>
              <Paragraph type="secondary" style={{ margin: 0 }}>
                {t('account.subscriptionSoon')}
              </Paragraph>
            </Space>
          </Card>
        </Col>
      </Row>
    </div>
  )
}
