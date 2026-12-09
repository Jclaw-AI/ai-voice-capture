import React, { useEffect, useState } from 'react'
import {
  Card,
  Row,
  Col,
  Statistic,
  Tag,
  Typography,
  Spin,
  Alert,
  Space,
  Empty,
  Progress,
} from 'antd'
import {
  RobotOutlined,
  TagsOutlined,
  SmileOutlined,
} from '@ant-design/icons'
import { useTranslation } from 'react-i18next'
import client from '../api/client'
import { colors as brand } from '../brand/tokens'

const { Title, Text } = Typography

function SentimentBar({ value, t }) {
  const normalized = value != null ? Math.round((value + 1) * 50) : null
  if (normalized == null) return <Text type="secondary">{t('analysis.na')}</Text>

  let color = brand.green
  if (normalized < 35) color = brand.red
  else if (normalized < 55) color = brand.orange

  return (
    <Space direction="vertical" style={{ width: '100%' }}>
      <Progress percent={normalized} strokeColor={color} format={() => `${value.toFixed(2)}`} size="small" />
      <Text type="secondary" style={{ fontSize: 12 }}>
        {normalized >= 60
          ? t('analysis.positive')
          : normalized >= 40
          ? t('analysis.neutral')
          : t('analysis.negative')}
      </Text>
    </Space>
  )
}

export default function Analysis() {
  const { t } = useTranslation()
  const [stats, setStats] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    fetchStats()
  }, [])

  const fetchStats = async () => {
    setLoading(true)
    setError('')
    try {
      const res = await client.get('/api/v1/admin/analysis-stats')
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

  const topTags = stats?.top_tags || []

  return (
    <div>
      <Title level={4} style={{ marginBottom: 24 }}>
        {t('analysis.title')}
      </Title>

      <Row gutter={[16, 16]} style={{ marginBottom: 24 }}>
        <Col xs={24} sm={12} lg={8}>
          <Card>
            <Statistic
              title={t('analysis.totalAnalyses')}
              value={stats?.total_analyses ?? 0}
              prefix={<RobotOutlined style={{ color: brand.primary }} />}
              valueStyle={{ color: brand.primary }}
            />
          </Card>
        </Col>

        <Col xs={24} sm={12} lg={8}>
          <Card>
            <Text type="secondary" style={{ fontSize: 14 }}>
              {t('analysis.avgSentimentScore')}
            </Text>
            <div style={{ marginTop: 16 }}>
              {stats?.avg_sentiment != null ? (
                <SentimentBar value={stats.avg_sentiment} t={t} />
              ) : (
                <Text type="secondary">{t('analysis.noData')}</Text>
              )}
            </div>
          </Card>
        </Col>

        <Col xs={24} sm={24} lg={8}>
          <Card>
            <Statistic
              title={t('analysis.uniqueTags')}
              value={topTags.length}
              prefix={<TagsOutlined style={{ color: brand.blue }} />}
              valueStyle={{ color: brand.blue }}
            />
          </Card>
        </Col>
      </Row>

      <Card
        title={
          <Space>
            <TagsOutlined />
            {t('analysis.topTags')}
          </Space>
        }
      >
        {topTags.length === 0 ? (
          <Empty image={Empty.PRESENTED_IMAGE_SIMPLE} description={t('analysis.noTags')} />
        ) : (
          <Space wrap size={[8, 12]}>
            {topTags.map((tagItem, index) => {
              const label = typeof tagItem === 'string' ? tagItem : tagItem.tag || tagItem.name
              const count = typeof tagItem === 'object' ? tagItem.count : null

              const colors = [
                'blue', 'green', 'cyan', 'purple', 'orange',
                'magenta', 'gold', 'lime', 'volcano', 'geekblue',
              ]
              const color = colors[index % colors.length]

              return (
                <Tag
                  key={label}
                  color={color}
                  style={{ fontSize: 13, padding: '4px 12px', borderRadius: 20 }}
                >
                  {label}
                  {count != null && (
                    <Text style={{ marginLeft: 6, fontSize: 11, opacity: 0.8, color: 'inherit' }}>
                      ({count})
                    </Text>
                  )}
                </Tag>
              )
            })}
          </Space>
        )}
      </Card>

      <Card
        style={{ marginTop: 16 }}
        title={
          <Space>
            <SmileOutlined style={{ color: brand.green }} />
            {t('analysis.aboutTitle')}
          </Space>
        }
      >
        <Row gutter={[16, 16]}>
          <Col xs={24} sm={12}>
            <Card size="small" style={{ background: brand.surface2, borderColor: brand.border }}>
              <Text strong>{t('analysis.transcriptionTitle')}</Text>
              <br />
              <Text type="secondary">{t('analysis.transcriptionDesc')}</Text>
            </Card>
          </Col>
          <Col xs={24} sm={12}>
            <Card size="small" style={{ background: brand.surface2, borderColor: brand.border }}>
              <Text strong>{t('analysis.sentimentTitle')}</Text>
              <br />
              <Text type="secondary">{t('analysis.sentimentDesc')}</Text>
            </Card>
          </Col>
          <Col xs={24} sm={12}>
            <Card size="small" style={{ background: brand.surface2, borderColor: brand.border }}>
              <Text strong>{t('analysis.smartTagsTitle')}</Text>
              <br />
              <Text type="secondary">{t('analysis.smartTagsDesc')}</Text>
            </Card>
          </Col>
          <Col xs={24} sm={12}>
            <Card size="small" style={{ background: brand.surface2, borderColor: brand.border }}>
              <Text strong>{t('analysis.actionItemsTitle')}</Text>
              <br />
              <Text type="secondary">{t('analysis.actionItemsDesc')}</Text>
            </Card>
          </Col>
        </Row>
      </Card>
    </div>
  )
}
