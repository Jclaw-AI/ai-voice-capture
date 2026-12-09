import React, { useEffect, useState, useCallback } from 'react'
import {
  Table,
  Input,
  Select,
  Space,
  Tag,
  Button,
  Drawer,
  Typography,
  Descriptions,
  Divider,
  Popconfirm,
  message,
  Spin,
  Empty,
  Row,
  Col,
  Card,
  List,
} from 'antd'
import {
  DeleteOutlined,
  ReloadOutlined,
  AudioOutlined,
} from '@ant-design/icons'
import dayjs from 'dayjs'
import { useTranslation } from 'react-i18next'
import i18n from '../i18n'
import client from '../api/client'
import { colors } from '../brand/tokens'

const { Title, Text, Paragraph } = Typography
const { Search } = Input

const STATUS_COLOR = {
  uploaded: 'blue',
  transcribing: 'orange',
  transcribed: 'cyan',
  analyzing: 'purple',
  done: 'green',
  error: 'red',
}

// Maps a sync source (including legacy values) to a display label
function srcLabel(s) {
  switch (s) {
    case 'device': case 'card': case 'ble': return i18n.t('recordings.sourceDevice')
    case 'import': return i18n.t('recordings.sourceImport')
    case 'app': case 'manual': return i18n.t('recordings.sourceApp')
    default: return s || '-'
  }
}

function fmtItem(item) {
  if (item == null) return ''
  if (typeof item === 'string') return item
  if (typeof item === 'object') {
    const text = item.content || item.task || item.text || ''
    const who = item.assignee ? `（${item.assignee}）` : ''
    const due = item.deadline || item.due || item.due_time || ''
    return [text, who, due ? `· ${due}` : ''].filter(Boolean).join(' ')
  }
  return String(item)
}

function formatDuration(seconds) {
  if (!seconds && seconds !== 0) return '-'
  const m = Math.floor(seconds / 60)
  const s = Math.floor(seconds % 60)
  return `${m}:${String(s).padStart(2, '0')}`
}

function formatSize(bytes) {
  if (!bytes && bytes !== 0) return '-'
  if (bytes >= 1024 * 1024 * 1024) return `${(bytes / 1024 / 1024 / 1024).toFixed(2)} GB`
  if (bytes >= 1024 * 1024) return `${(bytes / 1024 / 1024).toFixed(2)} MB`
  if (bytes >= 1024) return `${(bytes / 1024).toFixed(1)} KB`
  return `${bytes} B`
}

export default function Recordings() {
  const { t } = useTranslation()
  const [recordings, setRecordings] = useState([])
  const [total, setTotal] = useState(0)
  const [loading, setLoading] = useState(false)
  const [page, setPage] = useState(1)
  const [perPage] = useState(20)
  const [search, setSearch] = useState('')
  const [statusFilter, setStatusFilter] = useState('')

  const [drawerOpen, setDrawerOpen] = useState(false)
  const [selectedRecording, setSelectedRecording] = useState(null)
  const [analysis, setAnalysis] = useState(null)
  const [analysisLoading, setAnalysisLoading] = useState(false)
  const [detailLoading, setDetailLoading] = useState(false)

  const statusLabel = (s) =>
    s ? t(`recordingStatus.${s}`, { defaultValue: s }) : t('recordingStatus.unknown')

  const fetchRecordings = useCallback(async () => {
    setLoading(true)
    try {
      const params = { page, per_page: perPage }
      if (search) params.search = search
      if (statusFilter) params.status = statusFilter
      const res = await client.get('/api/v1/recordings/', { params })
      setRecordings(res.data.items || [])
      setTotal(res.data.total || 0)
    } catch (err) {
      message.error(t('recordings.loadFailed'))
    } finally {
      setLoading(false)
    }
  }, [page, perPage, search, statusFilter, t])

  useEffect(() => {
    fetchRecordings()
  }, [fetchRecordings])

  const openDrawer = async (record) => {
    setDrawerOpen(true)
    setSelectedRecording(record)
    setAnalysis(null)

    setDetailLoading(true)
    try {
      const res = await client.get(`/api/v1/recordings/${record.id}`)
      setSelectedRecording(res.data)
    } catch {
      // use list data as fallback
    } finally {
      setDetailLoading(false)
    }

    setAnalysisLoading(true)
    try {
      const res = await client.get(`/api/v1/analysis/recording/${record.id}`)
      setAnalysis(res.data)
    } catch {
      setAnalysis(null)
    } finally {
      setAnalysisLoading(false)
    }
  }

  const handleDelete = async (id) => {
    try {
      await client.delete(`/api/v1/recordings/${id}`)
      message.success(t('recordings.deleted'))
      fetchRecordings()
      if (selectedRecording?.id === id) {
        setDrawerOpen(false)
      }
    } catch {
      message.error(t('recordings.deleteFailed'))
    }
  }

  const columns = [
    {
      title: t('recordings.fileName'),
      dataIndex: 'file_name',
      key: 'file_name',
      ellipsis: true,
      render: (text, record) => (
        <Button type="link" style={{ padding: 0 }} onClick={() => openDrawer(record)}>
          <AudioOutlined style={{ marginRight: 6 }} />
          {text || record.original_filename || `Recording #${record.id}`}
        </Button>
      ),
    },
    {
      title: t('recordings.user'),
      dataIndex: 'user_email',
      key: 'user_email',
      ellipsis: true,
      render: (text, record) => text || record.user?.email || record.owner_email || '-',
    },
    {
      title: t('recordings.duration'),
      dataIndex: 'duration_seconds',
      key: 'duration_seconds',
      width: 90,
      render: (v) => formatDuration(v),
    },
    {
      title: t('common.status'),
      dataIndex: 'status',
      key: 'status',
      width: 120,
      render: (status) => (
        <Tag color={STATUS_COLOR[status] || 'default'}>{statusLabel(status)}</Tag>
      ),
    },
    {
      title: t('recordings.syncSource'),
      dataIndex: 'sync_source',
      key: 'sync_source',
      width: 110,
      render: (v) => srcLabel(v),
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
      width: 100,
      render: (_, record) => (
        <Popconfirm
          title={t('recordings.deleteConfirm')}
          description={t('recordings.deleteConfirmDesc')}
          onConfirm={() => handleDelete(record.id)}
          okText={t('common.delete')}
          okType="danger"
          cancelText={t('common.cancel')}
        >
          <Button type="text" danger icon={<DeleteOutlined />} size="small" />
        </Popconfirm>
      ),
    },
  ]

  return (
    <div>
      <Row justify="space-between" align="middle" style={{ marginBottom: 16 }}>
        <Col>
          <Title level={4} style={{ margin: 0 }}>
            {t('recordings.title')}
          </Title>
        </Col>
        <Col>
          <Button icon={<ReloadOutlined />} onClick={fetchRecordings}>
            {t('common.refresh')}
          </Button>
        </Col>
      </Row>

      <Card style={{ marginBottom: 16 }}>
        <Space wrap>
          <Search
            placeholder={t('recordings.searchPlaceholder')}
            allowClear
            style={{ width: 280 }}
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
          <Select
            placeholder={t('recordings.filterStatus')}
            allowClear
            style={{ width: 180 }}
            value={statusFilter || undefined}
            onChange={(v) => {
              setStatusFilter(v || '')
              setPage(1)
            }}
            options={[
              { label: t('recordingStatus.uploaded'), value: 'uploaded' },
              { label: t('recordingStatus.transcribing'), value: 'transcribing' },
              { label: t('recordingStatus.transcribed'), value: 'transcribed' },
              { label: t('recordingStatus.analyzing'), value: 'analyzing' },
              { label: t('recordingStatus.done'), value: 'done' },
              { label: t('recordingStatus.error'), value: 'error' },
            ]}
          />
        </Space>
      </Card>

      <Card bodyStyle={{ padding: 0 }}>
        <Table
          columns={columns}
          dataSource={recordings}
          rowKey="id"
          loading={loading}
          size="middle"
          pagination={{
            current: page,
            pageSize: perPage,
            total,
            showSizeChanger: false,
            showTotal: (count) => t('recordings.totalRecordings', { count }),
            onChange: (p) => setPage(p),
          }}
          locale={{ emptyText: <Empty description={t('recordings.noRecordings')} /> }}
          onRow={(record) => ({
            onClick: (e) => {
              if (e.target.closest('.ant-btn') || e.target.closest('.ant-popconfirm')) return
              openDrawer(record)
            },
            style: { cursor: 'pointer' },
          })}
        />
      </Card>

      <Drawer
        title={t('recordings.recordingDetail')}
        placement="right"
        width={520}
        open={drawerOpen}
        onClose={() => setDrawerOpen(false)}
        destroyOnClose
      >
        {detailLoading ? (
          <div style={{ textAlign: 'center', padding: '60px 0' }}>
            <Spin size="large" />
          </div>
        ) : selectedRecording ? (
          <>
            <Descriptions
              title={t('recordings.recordingInfo')}
              column={1}
              bordered
              size="small"
              style={{ marginBottom: 24 }}
            >
              <Descriptions.Item label={t('recordings.fileName')}>
                {selectedRecording.file_name || selectedRecording.original_filename || '-'}
              </Descriptions.Item>
              <Descriptions.Item label={t('common.status')}>
                <Tag color={STATUS_COLOR[selectedRecording.status] || 'default'}>
                  {statusLabel(selectedRecording.status)}
                </Tag>
              </Descriptions.Item>
              <Descriptions.Item label={t('recordings.duration')}>
                {formatDuration(selectedRecording.duration_seconds)}
              </Descriptions.Item>
              <Descriptions.Item label={t('recordings.fileSize')}>
                {formatSize(selectedRecording.file_size_bytes)}
              </Descriptions.Item>
              <Descriptions.Item label={t('recordings.language')}>
                {selectedRecording.language || '-'}
              </Descriptions.Item>
              <Descriptions.Item label={t('recordings.device')}>
                {selectedRecording.device_name || selectedRecording.device?.name || '-'}
              </Descriptions.Item>
              <Descriptions.Item label={t('recordings.syncSource')}>
                {srcLabel(selectedRecording.sync_source)}
              </Descriptions.Item>
              {selectedRecording.speaker_labels && Object.keys(selectedRecording.speaker_labels).length > 0 && (
                <Descriptions.Item label={t('recordings.speakers')}>
                  <Space wrap>
                    {Object.entries(selectedRecording.speaker_labels).map(([k, v]) => (
                      <Tag key={k} color="red">{t('recordings.speakerN', { n: k })} → {v}</Tag>
                    ))}
                  </Space>
                </Descriptions.Item>
              )}
              <Descriptions.Item label={t('common.createdAt')}>
                {selectedRecording.created_at
                  ? dayjs(selectedRecording.created_at).format('YYYY-MM-DD HH:mm')
                  : '-'}
              </Descriptions.Item>
            </Descriptions>

            {selectedRecording.transcript && (
              <>
                <Divider orientation="left">{t('recordings.transcript')}</Divider>
                <div
                  style={{
                    maxHeight: 200,
                    overflowY: 'auto',
                    background: colors.surface2,
                    padding: 12,
                    borderRadius: 6,
                    marginBottom: 24,
                    border: `1px solid ${colors.border}`,
                  }}
                >
                  <Text style={{ whiteSpace: 'pre-wrap', fontSize: 13 }}>
                    {selectedRecording.transcript}
                  </Text>
                </div>
              </>
            )}

            <Divider orientation="left">{t('recordings.aiAnalysis')}</Divider>
            {analysisLoading ? (
              <div style={{ textAlign: 'center', padding: '20px 0' }}>
                <Spin />
              </div>
            ) : analysis ? (
              <Space direction="vertical" style={{ width: '100%' }} size={16}>
                {analysis.insight && (
                  <Card size="small" title={t('recordings.insight')} style={{ background: 'rgba(255,59,48,0.06)' }}>
                    <Paragraph style={{ margin: 0 }}>{analysis.insight}</Paragraph>
                  </Card>
                )}
                {analysis.summary && (
                  <Card size="small" title={t('recordings.summary')}>
                    <Paragraph style={{ margin: 0 }}>{analysis.summary}</Paragraph>
                  </Card>
                )}

                {analysis.tags && analysis.tags.length > 0 && (
                  <div>
                    <Text strong>{t('recordings.tags')}: </Text>
                    <Space wrap style={{ marginTop: 6 }}>
                      {analysis.tags.map((tag) => (
                        <Tag key={tag} color="blue">
                          {tag}
                        </Tag>
                      ))}
                    </Space>
                  </div>
                )}

                {analysis.action_items && analysis.action_items.length > 0 && (
                  <Card size="small" title={t('recordings.actionItems')}>
                    <List
                      size="small"
                      dataSource={analysis.action_items}
                      renderItem={(item) => (
                        <List.Item style={{ padding: '4px 0' }}>
                          <Text>• {fmtItem(item)}</Text>
                        </List.Item>
                      )}
                    />
                  </Card>
                )}

                {analysis.reminders && analysis.reminders.length > 0 && (
                  <Card size="small" title={t('recordings.reminders')}>
                    <List
                      size="small"
                      dataSource={analysis.reminders}
                      renderItem={(item) => (
                        <List.Item style={{ padding: '4px 0' }}>
                          <Text>• {fmtItem(item)}</Text>
                        </List.Item>
                      )}
                    />
                  </Card>
                )}

                {analysis.commitments && analysis.commitments.length > 0 && (
                  <Card size="small" title={t('recordings.commitments')}>
                    <List
                      size="small"
                      dataSource={analysis.commitments}
                      renderItem={(c) => (
                        <List.Item style={{ padding: '4px 0' }}>
                          <Text>• {(c.who ? c.who + '：' : '') + (c.content || '')}</Text>
                        </List.Item>
                      )}
                    />
                  </Card>
                )}
              </Space>
            ) : (
              <Empty
                description={t('recordings.noAnalysis')}
                image={Empty.PRESENTED_IMAGE_SIMPLE}
              />
            )}

            <Divider />
            <Popconfirm
              title={t('recordings.deleteConfirm')}
              description={t('recordings.deleteConfirmDesc')}
              onConfirm={() => handleDelete(selectedRecording.id)}
              okText={t('common.delete')}
              okType="danger"
              cancelText={t('common.cancel')}
            >
              <Button danger icon={<DeleteOutlined />} block>
                {t('recordings.deleteRecording')}
              </Button>
            </Popconfirm>
          </>
        ) : null}
      </Drawer>
    </div>
  )
}
