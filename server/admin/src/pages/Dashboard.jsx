import React, { useEffect, useState } from 'react'
import {
  Row,
  Col,
  Card,
  Statistic,
  Typography,
  Spin,
  Alert,
  Space,
  Badge,
} from 'antd'
import {
  AudioOutlined,
  TeamOutlined,
  RobotOutlined,
  CloudServerOutlined,
  CheckCircleOutlined,
} from '@ant-design/icons'
import {
  BarChart,
  Bar,
  XAxis,
  YAxis,
  CartesianGrid,
  Tooltip,
  Legend,
  PieChart,
  Pie,
  Cell,
  ResponsiveContainer,
} from 'recharts'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import { colors } from '../brand/tokens'

const { Title, Text } = Typography

const STATUS_COLORS = {
  uploaded: colors.blue,
  transcribing: colors.orange,
  transcribed: colors.blue,
  analyzing: colors.primary,
  done: colors.green,
  error: colors.red,
}

const PLAN_COLORS = {
  free: colors.muted,
  pro: colors.brand,
  enterprise: colors.orange,
}

function StatCard({ icon, color, tint, title, value, hint }) {
  return (
    <Card hoverable style={{ height: '100%' }}>
      <Space align="start" size={16}>
        <div
          style={{
            width: 44,
            height: 44,
            borderRadius: 12,
            background: tint,
            color,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            fontSize: 22,
            flexShrink: 0,
          }}
        >
          {icon}
        </div>
        <div>
          <Statistic title={title} value={value} valueStyle={{ color, fontSize: 24 }} />
          {hint != null && (
            <Text type="secondary" style={{ fontSize: 12 }}>
              {hint}
            </Text>
          )}
        </div>
      </Space>
    </Card>
  )
}

export default function Dashboard() {
  const [stats, setStats] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const { t } = useTranslation()

  useEffect(() => {
    fetchStats()
  }, [])

  const fetchStats = async () => {
    setLoading(true)
    setError('')
    try {
      const res = await client.get('/api/v1/admin/stats')
      setStats(res.data)
    } catch (err) {
      setError(t('analysis.loadFailed'))
    } finally {
      setLoading(false)
    }
  }

  if (loading) {
    return (
      <div style={{ textAlign: 'center', padding: '80px 0' }}>
        <Spin size="large" />
      </div>
    )
  }

  if (error) {
    return <Alert message={error} type="error" showIcon />
  }

  const statusLabel = (name) => t(`recordingStatus.${name}`, { defaultValue: name })
  const planLabel = (name) => t(`plans.${name}`, { defaultValue: name })

  const statusData = stats?.status_breakdown
    ? Object.entries(stats.status_breakdown).map(([name, value]) => ({
        name,
        label: statusLabel(name),
        value,
      }))
    : []

  const planData = stats?.plan_breakdown
    ? Object.entries(stats.plan_breakdown).map(([name, value]) => ({
        name,
        label: planLabel(name),
        value,
      }))
    : []

  const storageDisplay = stats?.storage_used_mb
    ? stats.storage_used_mb >= 1024
      ? `${(stats.storage_used_mb / 1024).toFixed(2)} GB`
      : `${stats.storage_used_mb.toFixed(1)} MB`
    : '0 MB'

  return (
    <div>
      <Title level={4} style={{ marginBottom: 24 }}>
        {t('dashboard.title')}
      </Title>

      <Row gutter={[16, 16]} style={{ marginBottom: 24 }}>
        <Col xs={24} sm={12} lg={6}>
          <StatCard
            icon={<AudioOutlined />}
            color={colors.brand}
            tint={colors.surface2}
            title={t('dashboard.totalRecordings')}
            value={stats?.total_recordings ?? 0}
            hint={t('dashboard.today', { count: stats?.recordings_today ?? 0 })}
          />
        </Col>
        <Col xs={24} sm={12} lg={6}>
          <StatCard
            icon={<TeamOutlined />}
            color={colors.green}
            tint={colors.surface2}
            title={t('dashboard.totalUsers')}
            value={stats?.total_users ?? 0}
            hint={t('dashboard.activeUsers', { count: stats?.active_users_7d ?? 0 })}
          />
        </Col>
        <Col xs={24} sm={12} lg={6}>
          <StatCard
            icon={<RobotOutlined />}
            color={colors.primary}
            tint={colors.surface2}
            title={t('dashboard.aiAnalyses')}
            value={stats?.total_analyses ?? 0}
          />
        </Col>
        <Col xs={24} sm={12} lg={6}>
          <StatCard
            icon={<CloudServerOutlined />}
            color={colors.orange}
            tint={colors.surface2}
            title={t('dashboard.storageUsed')}
            value={storageDisplay}
          />
        </Col>
      </Row>

      <Row gutter={[16, 16]} style={{ marginBottom: 24 }}>
        <Col xs={24} lg={14}>
          <Card title={t('dashboard.statusBreakdown')}>
            {statusData.length === 0 ? (
              <div style={{ textAlign: 'center', padding: '40px 0', color: colors.muted }}>
                {t('common.noData')}
              </div>
            ) : (
              <ResponsiveContainer width="100%" height={260}>
                <BarChart data={statusData} margin={{ top: 10, right: 20, left: 0, bottom: 0 }}>
                  <CartesianGrid strokeDasharray="3 3" />
                  <XAxis dataKey="label" />
                  <YAxis allowDecimals={false} />
                  <Tooltip />
                  <Bar dataKey="value" name={t('dashboard.count')} radius={[6, 6, 0, 0]}>
                    {statusData.map((entry) => (
                      <Cell key={entry.name} fill={STATUS_COLORS[entry.name] || colors.brand} />
                    ))}
                  </Bar>
                </BarChart>
              </ResponsiveContainer>
            )}
          </Card>
        </Col>

        <Col xs={24} lg={10}>
          <Card title={t('dashboard.planDistribution')}>
            {planData.length === 0 ? (
              <div style={{ textAlign: 'center', padding: '40px 0', color: colors.muted }}>
                {t('common.noData')}
              </div>
            ) : (
              <ResponsiveContainer width="100%" height={260}>
                <PieChart>
                  <Pie
                    data={planData}
                    cx="50%"
                    cy="50%"
                    innerRadius={55}
                    outerRadius={90}
                    paddingAngle={2}
                    dataKey="value"
                    nameKey="label"
                    label={({ label, percent }) => `${label} ${(percent * 100).toFixed(0)}%`}
                  >
                    {planData.map((entry) => (
                      <Cell key={entry.name} fill={PLAN_COLORS[entry.name] || colors.muted} />
                    ))}
                  </Pie>
                  <Tooltip />
                  <Legend />
                </PieChart>
              </ResponsiveContainer>
            )}
          </Card>
        </Col>
      </Row>

      <Card
        title={
          <Space>
            <CheckCircleOutlined style={{ color: colors.green }} />
            {t('dashboard.systemActivity')}
          </Space>
        }
      >
        <Row gutter={[16, 8]}>
          <Col span={12}>
            <Text type="secondary">{t('dashboard.recordingsToday')}:</Text>{' '}
            <Text strong>{stats?.recordings_today ?? 0}</Text>
          </Col>
          <Col span={12}>
            <Text type="secondary">{t('dashboard.activeUsers7d')}:</Text>{' '}
            <Text strong>{stats?.active_users_7d ?? 0}</Text>
          </Col>
          <Col span={24} style={{ marginTop: 8 }}>
            <Badge status="success" text={t('dashboard.allOperational')} />
          </Col>
        </Row>
      </Card>
    </div>
  )
}
