import React, { useEffect, useState } from 'react'
import {
  Table,
  Tag,
  Button,
  Typography,
  Row,
  Col,
  Badge,
  Empty,
  message,
  Card,
  Tooltip,
} from 'antd'
import {
  ReloadOutlined,
  MobileOutlined,
  WifiOutlined,
} from '@ant-design/icons'
import dayjs from 'dayjs'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import { colors } from '../brand/tokens'

const { Title, Text } = Typography

function BatteryIndicator({ level }) {
  if (level == null) return <Text type="secondary">-</Text>
  let color = colors.green
  if (level <= 20) color = colors.red
  else if (level <= 40) color = colors.orange
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
      <div
        style={{
          display: 'inline-block',
          width: 28,
          height: 14,
          border: `2px solid ${colors.border}`,
          borderRadius: 3,
          position: 'relative',
          overflow: 'visible',
        }}
      >
        <div
          style={{
            position: 'absolute',
            top: 1,
            left: 1,
            width: `${Math.min(100, level)}%`,
            height: 8,
            background: color,
            borderRadius: 1,
            maxWidth: 'calc(100% - 2px)',
            transition: 'width 0.3s',
          }}
        />
        <div
          style={{
            position: 'absolute',
            right: -5,
            top: '50%',
            transform: 'translateY(-50%)',
            width: 3,
            height: 6,
            background: colors.border,
            borderRadius: '0 2px 2px 0',
          }}
        />
      </div>
      <Text style={{ fontSize: 12 }}>{level}%</Text>
    </span>
  )
}

export default function Devices() {
  const { t } = useTranslation()
  const [devices, setDevices] = useState([])
  const [loading, setLoading] = useState(false)

  useEffect(() => {
    fetchDevices()
  }, [])

  const fetchDevices = async () => {
    setLoading(true)
    try {
      const res = await client.get('/api/v1/devices/')
      setDevices(res.data?.items || res.data || [])
    } catch {
      message.error(t('devices.loadFailed'))
    } finally {
      setLoading(false)
    }
  }

  const columns = [
    {
      title: t('devices.deviceName'),
      dataIndex: 'device_name',
      key: 'device_name',
      render: (text, record) => (
        <span style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <MobileOutlined style={{ color: colors.brand }} />
          <span>{text || record.name || '-'}</span>
        </span>
      ),
    },
    {
      title: t('devices.deviceId'),
      dataIndex: 'device_uuid',
      key: 'device_uuid',
      ellipsis: true,
      render: (v) =>
        v ? (
          <Tooltip title={v}>
            <Text copyable={{ text: v }} style={{ fontFamily: 'monospace', fontSize: 12 }}>
              {v.length > 20 ? `${v.slice(0, 20)}...` : v}
            </Text>
          </Tooltip>
        ) : (
          <Text type="secondary">-</Text>
        ),
    },
    {
      title: t('devices.macAddress'),
      dataIndex: 'mac_address',
      key: 'mac_address',
      render: (v) =>
        v ? (
          <Text copyable={{ text: v }} style={{ fontFamily: 'monospace', fontSize: 12 }}>
            {v}
          </Text>
        ) : (
          <Text type="secondary">-</Text>
        ),
    },
    {
      title: t('devices.lastSync'),
      dataIndex: 'last_sync_at',
      key: 'last_sync_at',
      width: 160,
      render: (v) =>
        v ? (
          <Tooltip title={dayjs(v).format('YYYY-MM-DD HH:mm:ss')}>
            {dayjs(v).format('YYYY-MM-DD HH:mm')}
          </Tooltip>
        ) : (
          <Text type="secondary">{t('common.never')}</Text>
        ),
    },
    {
      title: t('devices.battery'),
      dataIndex: 'battery_level',
      key: 'battery_level',
      width: 100,
      render: (v) => {
        if (v == null || v === '') return <Text type="secondary">-</Text>
        const n = parseInt(String(v).replace('%', ''), 10)
        return Number.isFinite(n) ? <BatteryIndicator level={n} /> : <Text>{String(v)}</Text>
      },
    },
    {
      title: t('devices.firmware'),
      dataIndex: 'firmware_version',
      key: 'firmware_version',
      width: 100,
      render: (v) => (v ? <Text>{v}</Text> : <Text type="secondary">-</Text>),
    },
    {
      title: t('common.status'),
      dataIndex: 'is_active',
      key: 'is_active',
      width: 100,
      render: (isActive, record) => {
        const active = isActive ?? record.status === 'active'
        return active ? (
          <Badge status="success" text={t('devices.online')} />
        ) : (
          <Badge status="default" text={t('devices.offline')} />
        )
      },
    },
    {
      title: t('devices.user'),
      dataIndex: 'user_email',
      key: 'user_email',
      ellipsis: true,
      render: (v, record) =>
        v || record.owner_email || record.user?.email || (
          <Text type="secondary">{t('common.unassigned')}</Text>
        ),
    },
  ]

  const onlineCount = devices.filter((d) => d.is_active || d.status === 'active').length
  const offlineCount = devices.filter((d) => !d.is_active && d.status !== 'active').length

  return (
    <div>
      <Row justify="space-between" align="middle" style={{ marginBottom: 16 }}>
        <Col>
          <Title level={4} style={{ margin: 0 }}>
            {t('devices.title')}
          </Title>
        </Col>
        <Col>
          <Button icon={<ReloadOutlined />} onClick={fetchDevices}>
            {t('common.refresh')}
          </Button>
        </Col>
      </Row>

      <Card style={{ marginBottom: 16 }}>
        <Row gutter={24}>
          <Col>
            <span style={{ color: colors.muted }}>
              <WifiOutlined style={{ marginRight: 6 }} />
              {t('devices.totalDevices')}: <strong>{devices.length}</strong>
            </span>
          </Col>
          <Col>
            <span style={{ color: colors.green }}>
              {t('devices.online')}: <strong>{onlineCount}</strong>
            </span>
          </Col>
          <Col>
            <span style={{ color: colors.muted }}>
              {t('devices.offline')}: <strong>{offlineCount}</strong>
            </span>
          </Col>
        </Row>
      </Card>

      <Card bodyStyle={{ padding: 0 }}>
        <Table
          columns={columns}
          dataSource={devices}
          rowKey={(r) => r.id || r.ble_uuid || r.mac_address}
          loading={loading}
          size="middle"
          pagination={{
            pageSize: 20,
            showTotal: (count) => `${t('common.total')} ${count}`,
          }}
          locale={{ emptyText: <Empty description={t('devices.noDevices')} /> }}
        />
      </Card>
    </div>
  )
}
