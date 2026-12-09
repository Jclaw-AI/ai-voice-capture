import React, { useEffect, useState } from 'react'
import {
  Card,
  Row,
  Col,
  Typography,
  Button,
  Space,
  Spin,
  Divider,
  Tag,
  List,
  Tooltip,
  Input,
  Form,
  Collapse,
  Segmented,
  Alert,
  message,
} from 'antd'
import {
  CheckCircleFilled,
  CloseCircleFilled,
  ReloadOutlined,
  ApiOutlined,
  DatabaseOutlined,
  CloudServerOutlined,
  GlobalOutlined,
  LinkOutlined,
  FileTextOutlined,
  RobotOutlined,
  AudioOutlined,
  FileSearchOutlined,
  ThunderboltOutlined,
} from '@ant-design/icons'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import { colors } from '../brand/tokens'

const { Title, Text } = Typography

function KeyStatusTag({ entry }) {
  const { t } = useTranslation()
  if (!entry) return null
  if (entry.set) {
    return (
      <Tag color="green">
        {t('aiSettings.set')} · {entry.preview} ·{' '}
        {entry.source === 'database' ? t('aiSettings.fromDb') : t('aiSettings.fromEnv')}
      </Tag>
    )
  }
  return <Tag color="default">{t('aiSettings.notSet')}</Tag>
}

function ChannelSection({ channel, info, onSaved }) {
  const { t } = useTranslation()
  const [saving, setSaving] = useState(false)
  const [testing, setTesting] = useState(false)
  const [fields, setFields] = useState({
    base_url: '',
    model: '',
    language: '',
    provider: 'openai',
    api_key: '',
  })

  // Map a channel + logical field name to the flat backend key.
  const flatKey = (logical) => {
    const prefix = { asr: 'ASR', llm: 'LLM', embedding: 'EMBED' }[channel]
    const suffix = {
      base_url: 'BASE_URL',
      api_key: 'API_KEY',
      model: 'MODEL',
      language: 'LANGUAGE',
      provider: 'PROVIDER',
    }[logical]
    return `${prefix}_${suffix}`
  }

  useEffect(() => {
    if (!info) return
    setFields({
      base_url: info.base_url || '',
      model: info.model || '',
      language: info.language || '',
      provider: info.provider || 'openai',
      api_key: '',
    })
  }, [info])

  const isOpenai = fields.provider === 'openai'
  const isOllama = fields.provider === 'ollama'
  const hasProvider = channel === 'llm' || channel === 'embedding'

  const providerOptions = {
    llm: [
      { label: t('aiSettings.providerOpenai'), value: 'openai' },
      { label: t('aiSettings.providerAnthropic'), value: 'anthropic' },
    ],
    embedding: [
      { label: t('aiSettings.providerOpenai'), value: 'openai' },
      { label: t('aiSettings.providerOllama'), value: 'ollama' },
    ],
  }[channel] || []

  const placeholders = {
    asr: {
      base_url: 'https://api.openai.com/v1',
      model: 'whisper-1',
      language: 'ja',
    },
    llm: {
      base_url: isOpenai ? 'https://apirouter.jp/v1' : 'https://apirouter.jp',
      model: isOpenai ? 'gpt-4o-mini' : 'claude-haiku-4-5',
    },
    embedding: {
      base_url: isOllama ? 'https://ollama.com' : 'https://api.openai.com/v1',
      model: isOllama ? 'qwen3-embedding' : 'text-embedding-3-small',
    },
  }[channel]

  const save = async () => {
    setSaving(true)
    try {
      const payload = {}
      // Always send the editable text fields for this channel.
      payload[flatKey('base_url')] = fields.base_url
      payload[flatKey('model')] = fields.model
      if (channel === 'asr') payload[flatKey('language')] = fields.language
      if (hasProvider) payload[flatKey('provider')] = fields.provider
      // Send API key only if the user typed something (empty would clear it).
      if (fields.api_key) payload[flatKey('api_key')] = fields.api_key
      await client.put('/api/v1/admin/settings', payload)
      message.success(t('aiSettings.saved'))
      setFields((f) => ({ ...f, api_key: '' }))
      if (onSaved) onSaved()
    } catch {
      message.error(t('aiSettings.saveFailed'))
    } finally {
      setSaving(false)
    }
  }

  const test = async () => {
    setTesting(true)
    try {
      const res = await client.post('/api/v1/admin/settings/test', { channel })
      const data = res.data || {}
      if (data.ok) {
        const msg = data.detail ? `${data.message} — ${data.detail}` : data.message
        message.success(msg)
      } else {
        message.error(data.message || t('aiSettings.saveFailed'))
      }
    } catch (err) {
      const msg = err?.response?.data?.message || t('aiSettings.saveFailed')
      message.error(msg)
    } finally {
      setTesting(false)
    }
  }

  const keyEntry = info?.api_key
  const keyPlaceholder =
    keyEntry?.set && keyEntry.preview ? keyEntry.preview : t('aiSettings.placeholder')

  return (
    <Form layout="vertical">
      {hasProvider && (
        <Form.Item label={t('aiSettings.provider')}>
          <Segmented
            value={fields.provider}
            onChange={(val) => setFields({ ...fields, provider: val })}
            options={providerOptions}
          />
          {channel === 'llm' && isOpenai && (
            <div style={{ marginTop: 8 }}>
              <Alert type="info" showIcon message={t('aiSettings.openaiHint')} />
            </div>
          )}
          {channel === 'embedding' && isOllama && (
            <div style={{ marginTop: 8 }}>
              <Alert type="info" showIcon message={t('aiSettings.ollamaHint')} />
            </div>
          )}
        </Form.Item>
      )}

      <Form.Item label={t('aiSettings.endpoint')}>
        <Input
          placeholder={placeholders.base_url}
          value={fields.base_url}
          onChange={(e) => setFields({ ...fields, base_url: e.target.value })}
        />
      </Form.Item>

      <Form.Item
        label={
          <Space>
            {t('aiSettings.apiKey')}
            <KeyStatusTag entry={keyEntry} />
          </Space>
        }
      >
        <Input.Password
          placeholder={keyPlaceholder}
          value={fields.api_key}
          onChange={(e) => setFields({ ...fields, api_key: e.target.value })}
          autoComplete="new-password"
        />
      </Form.Item>

      <Row gutter={16}>
        <Col xs={24} sm={channel === 'asr' ? 12 : 24}>
          <Form.Item label={t('aiSettings.model')}>
            <Input
              placeholder={placeholders.model}
              value={fields.model}
              onChange={(e) => setFields({ ...fields, model: e.target.value })}
            />
          </Form.Item>
        </Col>
        {channel === 'asr' && (
          <Col xs={24} sm={12}>
            <Form.Item label={t('aiSettings.language')}>
              <Input
                placeholder={placeholders.language}
                value={fields.language}
                onChange={(e) => setFields({ ...fields, language: e.target.value })}
              />
            </Form.Item>
          </Col>
        )}
      </Row>

      <Space>
        <Button type="primary" onClick={save} loading={saving}>
          {t('aiSettings.saveSection')}
        </Button>
        <Tooltip title={t('aiSettings.saveBeforeTest')}>
          <Button onClick={test} loading={testing}>
            {testing ? t('aiSettings.testing') : t('aiSettings.test')}
          </Button>
        </Tooltip>
      </Space>
    </Form>
  )
}

function AISettingsCard() {
  const { t } = useTranslation()
  const [loading, setLoading] = useState(true)
  const [info, setInfo] = useState(null)

  const fetchSettings = async () => {
    setLoading(true)
    try {
      const res = await client.get('/api/v1/admin/settings')
      setInfo(res.data)
    } catch {
      message.error(t('aiSettings.loadFailed'))
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    fetchSettings()
  }, [])

  const sectionHeader = (icon, title, desc) => (
    <Space>
      {icon}
      <span>
        <Text strong>{title}</Text>
        <br />
        <Text type="secondary" style={{ fontSize: 12 }}>
          {desc}
        </Text>
      </span>
    </Space>
  )

  const items = [
    {
      key: 'asr',
      label: sectionHeader(
        <AudioOutlined style={{ color: colors.brand, fontSize: 18 }} />,
        t('aiSettings.asrTitle'),
        t('aiSettings.asrDesc')
      ),
      children: <ChannelSection channel="asr" info={info?.asr} onSaved={fetchSettings} />,
    },
    {
      key: 'llm',
      label: sectionHeader(
        <ThunderboltOutlined style={{ color: colors.green, fontSize: 18 }} />,
        t('aiSettings.llmTitle'),
        t('aiSettings.llmDesc')
      ),
      children: <ChannelSection channel="llm" info={info?.llm} onSaved={fetchSettings} />,
    },
    {
      key: 'embedding',
      label: sectionHeader(
        <FileSearchOutlined style={{ color: colors.primary, fontSize: 18 }} />,
        t('aiSettings.embedTitle'),
        t('aiSettings.embedDesc')
      ),
      children: (
        <ChannelSection channel="embedding" info={info?.embedding} onSaved={fetchSettings} />
      ),
    },
  ]

  return (
    <Card
      title={
        <Space>
          <RobotOutlined style={{ color: colors.brand }} />
          {t('aiSettings.title')}
        </Space>
      }
      style={{ marginBottom: 16 }}
      loading={loading}
    >
      <Text type="secondary" style={{ fontSize: 13 }}>
        {t('aiSettings.desc')}
      </Text>
      <div style={{ marginTop: 8 }}>
        <Text type="secondary" style={{ fontSize: 12 }}>
          {t('aiSettings.keyHint')}
        </Text>
      </div>
      {!loading && (
        <Collapse
          style={{ marginTop: 16 }}
          defaultActiveKey={['asr', 'llm', 'embedding']}
          items={items}
        />
      )}
    </Card>
  )
}

function ServiceCard({ name, icon, status, description, t }) {
  const ok = status === 'ok' || status === true || status === 'healthy'
  return (
    <Card size="small" style={{ height: '100%' }}>
      <Space align="start">
        <div
          style={{
            width: 44,
            height: 44,
            borderRadius: 8,
            background: colors.surface2,
            border: `1px solid ${colors.border}`,
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            fontSize: 22,
          }}
        >
          {icon}
        </div>
        <div>
          <Text strong>{name}</Text>
          <br />
          {ok ? (
            <Tag color="green" icon={<CheckCircleFilled />}>
              {t('system.operational')}
            </Tag>
          ) : (
            <Tag color="red" icon={<CloseCircleFilled />}>
              {t('system.errorStatus')}
            </Tag>
          )}
          {description && (
            <div>
              <Text type="secondary" style={{ fontSize: 12 }}>
                {description}
              </Text>
            </div>
          )}
        </div>
      </Space>
    </Card>
  )
}

export default function System() {
  const { t } = useTranslation()
  const [health, setHealth] = useState(null)
  const [healthLoading, setHealthLoading] = useState(false)
  const [healthError, setHealthError] = useState('')
  const [lastChecked, setLastChecked] = useState(null)

  useEffect(() => {
    checkHealth()
  }, [])

  const checkHealth = async () => {
    setHealthLoading(true)
    setHealthError('')
    try {
      const res = await client.get('/health')
      setHealth(res.data)
      setLastChecked(new Date())
    } catch (err) {
      setHealthError(t('system.healthCheckFailed'))
      setHealth(null)
      setLastChecked(new Date())
    } finally {
      setHealthLoading(false)
    }
  }

  const isHealthy = health?.status === 'ok' || health?.status === 'healthy'

  const services = [
    {
      name: t('system.apiServer'),
      icon: <ApiOutlined style={{ color: colors.brand }} />,
      status: isHealthy ? 'ok' : 'error',
      description: t('system.apiServerDesc'),
    },
    {
      name: t('system.postgresql'),
      icon: <DatabaseOutlined style={{ color: colors.green }} />,
      status: health?.database ?? (isHealthy ? 'ok' : 'unknown'),
      description: t('system.postgresqlDesc'),
    },
    {
      name: t('system.redis'),
      icon: <CloudServerOutlined style={{ color: colors.red }} />,
      status: health?.redis ?? (isHealthy ? 'ok' : 'unknown'),
      description: t('system.redisDesc'),
    },
    {
      name: t('system.nginx'),
      icon: <GlobalOutlined style={{ color: colors.primary }} />,
      status: 'ok',
      description: t('system.nginxDesc'),
    },
  ]

  const quickLinks = [
    {
      label: t('system.apiDocs'),
      url: '/docs',
      icon: <FileTextOutlined />,
      description: t('system.apiDocsDesc'),
    },
    {
      label: t('system.healthCheck'),
      url: '/health',
      icon: <CheckCircleFilled style={{ color: colors.green }} />,
      description: t('system.healthCheckDesc'),
    },
    {
      label: t('system.apiRedoc'),
      url: '/redoc',
      icon: <ApiOutlined />,
      description: t('system.apiRedocDesc'),
    },
  ]

  return (
    <div>
      <Row justify="space-between" align="middle" style={{ marginBottom: 24 }}>
        <Col>
          <Title level={4} style={{ margin: 0 }}>
            {t('system.title')}
          </Title>
        </Col>
        <Col>
          <Button icon={<ReloadOutlined />} onClick={checkHealth} loading={healthLoading}>
            {t('system.checkHealth')}
          </Button>
        </Col>
      </Row>

      <Card style={{ marginBottom: 16 }}>
        <Row align="middle" justify="space-between">
          <Col>
            <Space size={16}>
              {healthLoading ? (
                <Spin />
              ) : isHealthy ? (
                <CheckCircleFilled style={{ fontSize: 36, color: colors.green }} />
              ) : (
                <CloseCircleFilled style={{ fontSize: 36, color: colors.red }} />
              )}
              <div>
                <Title level={5} style={{ margin: 0 }}>
                  {t('system.systemHealth')}
                </Title>
                {healthLoading ? (
                  <Text type="secondary">{t('system.checking')}</Text>
                ) : healthError ? (
                  <Text type="danger">{healthError}</Text>
                ) : isHealthy ? (
                  <Text style={{ color: colors.green }}>{t('system.allOperational')}</Text>
                ) : (
                  <Text type="danger">{t('system.degraded')}</Text>
                )}
              </div>
            </Space>
          </Col>
          <Col>
            {lastChecked && (
              <Tooltip title={lastChecked.toLocaleString()}>
                <Text type="secondary" style={{ fontSize: 12 }}>
                  {t('system.lastChecked')}: {lastChecked.toLocaleTimeString()}
                </Text>
              </Tooltip>
            )}
          </Col>
        </Row>

        {health && (
          <>
            <Divider style={{ margin: '12px 0' }} />
            <Space wrap>
              {Object.entries(health).map(([key, value]) => (
                <Tag key={key} color={value === 'ok' || value === true ? 'green' : 'default'}>
                  {key}: {String(value)}
                </Tag>
              ))}
            </Space>
          </>
        )}
      </Card>

      <AISettingsCard />

      <Title level={5} style={{ marginBottom: 12 }}>
        {t('system.services')}
      </Title>
      <Row gutter={[16, 16]} style={{ marginBottom: 24 }}>
        {services.map((svc) => (
          <Col key={svc.name} xs={24} sm={12} lg={6}>
            <ServiceCard {...svc} t={t} />
          </Col>
        ))}
      </Row>

      <Row gutter={[16, 16]}>
        <Col xs={24} lg={12}>
          <Card title={t('system.apiInfo')}>
            <List size="small">
              <List.Item>
                <Text type="secondary">{t('system.version')}:</Text>
                <Text strong style={{ marginLeft: 8 }}>
                  {health?.version || 'v1.0.0'}
                </Text>
              </List.Item>
              <List.Item>
                <Text type="secondary">{t('system.environment')}:</Text>
                <Text strong style={{ marginLeft: 8 }}>
                  {health?.env || t('system.production')}
                </Text>
              </List.Item>
              <List.Item>
                <Text type="secondary">{t('system.uptime')}:</Text>
                <Text strong style={{ marginLeft: 8 }}>
                  {health?.uptime || t('analysis.na')}
                </Text>
              </List.Item>
              <List.Item>
                <Text type="secondary">{t('system.apiBase')}:</Text>
                <Text strong style={{ marginLeft: 8, fontFamily: 'monospace' }}>
                  /api/v1
                </Text>
              </List.Item>
            </List>
          </Card>
        </Col>

        <Col xs={24} lg={12}>
          <Card title={t('system.quickLinks')}>
            <Space direction="vertical" style={{ width: '100%' }} size={8}>
              {quickLinks.map((link) => (
                <a key={link.url} href={link.url} target="_blank" rel="noopener noreferrer">
                  <Card
                    size="small"
                    hoverable
                    style={{ cursor: 'pointer' }}
                    bodyStyle={{ padding: '8px 16px' }}
                  >
                    <Space>
                      {link.icon}
                      <div>
                        <Text strong>{link.label}</Text>
                        <br />
                        <Text type="secondary" style={{ fontSize: 12 }}>
                          {link.description}
                        </Text>
                      </div>
                      <LinkOutlined style={{ marginLeft: 'auto', color: colors.brand }} />
                    </Space>
                  </Card>
                </a>
              ))}
            </Space>
          </Card>
        </Col>
      </Row>
    </div>
  )
}
