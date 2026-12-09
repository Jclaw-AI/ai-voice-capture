import React, { useEffect, useState, useCallback } from 'react'
import {
  Table,
  Input,
  Space,
  Tag,
  Button,
  Select,
  Popconfirm,
  message,
  Typography,
  Row,
  Col,
  Card,
  Badge,
  Empty,
  Modal,
  List,
} from 'antd'
import {
  ReloadOutlined,
  UserOutlined,
  CheckCircleOutlined,
  StopOutlined,
  TeamOutlined,
  SoundOutlined,
} from '@ant-design/icons'
import dayjs from 'dayjs'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import { colors } from '../brand/tokens'

const { Title } = Typography
const { Search } = Input

const PLAN_COLOR = {
  free: 'default',
  pro: 'blue',
  enterprise: 'gold',
}

export default function Users() {
  const { t } = useTranslation()
  const [users, setUsers] = useState([])
  const [total, setTotal] = useState(0)
  const [loading, setLoading] = useState(false)
  const [page, setPage] = useState(1)
  const [perPage] = useState(20)
  const [search, setSearch] = useState('')
  const [updatingId, setUpdatingId] = useState(null)
  const [vpUser, setVpUser] = useState(null)
  const [vpList, setVpList] = useState([])
  const [vpLoading, setVpLoading] = useState(false)

  const openVoiceprints = async (record) => {
    setVpUser(record); setVpList([]); setVpLoading(true)
    try {
      const r = await client.get(`/api/v1/admin/users/${record.id}/voiceprints`)
      setVpList(r.data.items || [])
    } catch (e) {
      message.error(t('users.voiceprintsLoadFailed'))
    }
    setVpLoading(false)
  }

  const playSample = async (profileId) => {
    try {
      const r = await client.get(`/api/v1/admin/voiceprints/${profileId}/sample`, { responseType: 'blob' })
      const url = URL.createObjectURL(r.data)
      new Audio(url).play()
    } catch (e) {
      message.error(t('users.noSample'))
    }
  }

  const planLabel = (plan) => t(`plans.${plan}`, { defaultValue: plan || 'free' })

  const fetchUsers = useCallback(async () => {
    setLoading(true)
    try {
      const params = { page, per_page: perPage }
      if (search) params.search = search
      const res = await client.get('/api/v1/admin/users', { params })
      setUsers(res.data.items || [])
      setTotal(res.data.total || 0)
    } catch (err) {
      message.error(t('users.loadFailed'))
    } finally {
      setLoading(false)
    }
  }, [page, perPage, search, t])

  useEffect(() => {
    fetchUsers()
  }, [fetchUsers])

  const toggleActive = async (user) => {
    setUpdatingId(user.id)
    try {
      await client.patch(`/api/v1/admin/users/${user.id}`, {
        is_active: !user.is_active,
      })
      message.success(user.is_active ? t('users.deactivated') : t('users.activated'))
      fetchUsers()
    } catch {
      message.error(t('users.statusUpdateFailed'))
    } finally {
      setUpdatingId(null)
    }
  }

  const changePlan = async (userId, plan) => {
    setUpdatingId(userId)
    try {
      await client.patch(`/api/v1/admin/users/${userId}`, { plan })
      message.success(t('users.planUpdated', { plan: planLabel(plan) }))
      fetchUsers()
    } catch {
      message.error(t('users.planUpdateFailed'))
    } finally {
      setUpdatingId(null)
    }
  }

  const columns = [
    {
      title: t('users.username'),
      dataIndex: 'username',
      key: 'username',
      render: (text, record) => (
        <Space>
          <UserOutlined style={{ color: colors.brand }} />
          <span>{text || record.name || '-'}</span>
        </Space>
      ),
    },
    {
      title: t('users.email'),
      dataIndex: 'email',
      key: 'email',
      ellipsis: true,
    },
    {
      title: t('users.plan'),
      dataIndex: 'plan',
      key: 'plan',
      width: 100,
      render: (plan) => (
        <Tag color={PLAN_COLOR[plan] || 'default'}>{planLabel(plan)}</Tag>
      ),
    },
    {
      title: t('users.aiQuotaUsed'),
      key: 'quota',
      width: 130,
      render: (_, record) => {
        const used = record.ai_quota_used ?? record.quota_used ?? 0
        const limit = record.ai_quota_limit ?? record.quota_limit ?? null
        if (limit) return `${used} / ${limit}`
        return `${used}`
      },
    },
    {
      title: t('common.status'),
      dataIndex: 'is_active',
      key: 'is_active',
      width: 100,
      render: (isActive) =>
        isActive ? (
          <Badge status="success" text={t('users.active')} />
        ) : (
          <Badge status="error" text={t('users.inactive')} />
        ),
    },
    {
      title: t('common.createdAt'),
      dataIndex: 'created_at',
      key: 'created_at',
      width: 160,
      render: (v) => (v ? dayjs(v).format('YYYY-MM-DD HH:mm') : '-'),
    },
    {
      title: t('common.actions'),
      key: 'actions',
      width: 240,
      render: (_, record) => (
        <Space size="small">
          <Button size="small" icon={<TeamOutlined />} onClick={() => openVoiceprints(record)}>
            {t('users.people')}
          </Button>
          <Popconfirm
            title={record.is_active ? t('users.deactivateConfirm') : t('users.activateConfirm')}
            onConfirm={() => toggleActive(record)}
            okText={t('common.yes')}
            cancelText={t('common.no')}
          >
            <Button
              size="small"
              type={record.is_active ? 'default' : 'primary'}
              icon={record.is_active ? <StopOutlined /> : <CheckCircleOutlined />}
              loading={updatingId === record.id}
              danger={record.is_active}
            >
              {record.is_active ? t('users.deactivate') : t('users.activate')}
            </Button>
          </Popconfirm>

          <Select
            size="small"
            value={record.plan || 'free'}
            style={{ width: 120 }}
            onChange={(v) => changePlan(record.id, v)}
            loading={updatingId === record.id}
            options={[
              { label: t('plans.free'), value: 'free' },
              { label: t('plans.pro'), value: 'pro' },
              { label: t('plans.enterprise'), value: 'enterprise' },
            ]}
          />
        </Space>
      ),
    },
  ]

  return (
    <div>
      <Row justify="space-between" align="middle" style={{ marginBottom: 16 }}>
        <Col>
          <Title level={4} style={{ margin: 0 }}>
            {t('users.title')}
          </Title>
        </Col>
        <Col>
          <Button icon={<ReloadOutlined />} onClick={fetchUsers}>
            {t('common.refresh')}
          </Button>
        </Col>
      </Row>

      <Card style={{ marginBottom: 16 }}>
        <Search
          placeholder={t('users.searchPlaceholder')}
          allowClear
          style={{ width: 300 }}
          onSearch={(v) => {
            setSearch(v)
            setPage(1)
          }}
          onChange={(e) => {
            if (!e.target.value) {
              setSearch('')
              setPage(1)
            }
          }}
        />
      </Card>

      <Card bodyStyle={{ padding: 0 }}>
        <Table
          columns={columns}
          dataSource={users}
          rowKey="id"
          loading={loading}
          size="middle"
          pagination={{
            current: page,
            pageSize: perPage,
            total,
            showSizeChanger: false,
            showTotal: (count) => t('users.totalUsers', { count }),
            onChange: (p) => setPage(p),
          }}
          locale={{ emptyText: <Empty description={t('users.noUsers')} /> }}
        />
      </Card>

      <Modal
        open={!!vpUser}
        title={vpUser ? `${vpUser.username || vpUser.email} · ${t('users.people')}` : ''}
        footer={null}
        onCancel={() => setVpUser(null)}
      >
        <List
          loading={vpLoading}
          dataSource={vpList}
          locale={{ emptyText: <Empty description={t('users.noPeople')} /> }}
          renderItem={(p) => (
            <List.Item
              actions={[
                p.has_sample ? (
                  <Button size="small" icon={<SoundOutlined />} onClick={() => playSample(p.id)}>
                    {t('users.playSample')}
                  </Button>
                ) : null,
              ]}
            >
              <List.Item.Meta
                avatar={<UserOutlined style={{ fontSize: 18, color: colors.primary }} />}
                title={p.name}
                description={`${t('users.samples')}: ${p.sample_count}`}
              />
            </List.Item>
          )}
        />
      </Modal>
    </div>
  )
}
