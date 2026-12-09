import React, { useEffect, useState } from 'react'
import { Card, Tabs, Input, Button, Typography, Space, message, Spin } from 'antd'
import { FileProtectOutlined, SaveOutlined } from '@ant-design/icons'
import { useTranslation } from 'react-i18next'
import client from '../api/client'

const { Title, Text } = Typography

function DocEditor({ slug }) {
  const { t } = useTranslation()
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [title, setTitle] = useState('')
  const [content, setContent] = useState('')
  const [updatedAt, setUpdatedAt] = useState(null)

  const load = async () => {
    setLoading(true)
    try {
      const res = await client.get(`/api/v1/legal/${slug}`)
      const data = res.data || {}
      setTitle(data.title || '')
      setContent(data.content || '')
      setUpdatedAt(data.updated_at || null)
    } catch {
      message.error(t('legal.saveFailed'))
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    load()
  }, [slug])

  const save = async () => {
    setSaving(true)
    try {
      await client.put(`/api/v1/legal/${slug}`, { title, content })
      message.success(t('legal.saved'))
      load()
    } catch {
      message.error(t('legal.saveFailed'))
    } finally {
      setSaving(false)
    }
  }

  if (loading) {
    return (
      <div style={{ textAlign: 'center', padding: 48 }}>
        <Spin />
      </div>
    )
  }

  return (
    <Space direction="vertical" style={{ width: '100%' }} size={16}>
      <div>
        <Text type="secondary" style={{ fontSize: 13 }}>
          {t('legal.docTitle')}
        </Text>
        <Input
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          style={{ marginTop: 4 }}
        />
      </div>

      <div>
        <Space>
          <Text type="secondary" style={{ fontSize: 13 }}>
            {t('legal.content')}
          </Text>
          <Text type="secondary" style={{ fontSize: 12 }}>
            ({t('legal.markdownHint')})
          </Text>
        </Space>
        <Input.TextArea
          value={content}
          onChange={(e) => setContent(e.target.value)}
          autoSize={{ minRows: 20, maxRows: 40 }}
          style={{ marginTop: 4, fontFamily: 'monospace' }}
        />
      </div>

      <Space>
        <Button type="primary" icon={<SaveOutlined />} loading={saving} onClick={save}>
          {t('legal.save')}
        </Button>
        {updatedAt && (
          <Text type="secondary" style={{ fontSize: 12 }}>
            {t('legal.updatedAt')}: {new Date(updatedAt).toLocaleString()}
          </Text>
        )}
      </Space>
    </Space>
  )
}

export default function Legal() {
  const { t } = useTranslation()
  const [loading, setLoading] = useState(true)
  const [docs, setDocs] = useState([])

  useEffect(() => {
    client
      .get('/api/v1/legal')
      .then((res) => {
        setDocs(Array.isArray(res.data) ? res.data : [])
      })
      .catch(() => {
        message.error(t('legal.saveFailed'))
      })
      .finally(() => setLoading(false))
  }, [])

  const items = docs.map((doc) => ({
    key: doc.slug,
    label: doc.title || t(`legal.${doc.slug}`),
    children: <DocEditor slug={doc.slug} />,
  }))

  return (
    <Card
      title={
        <Space>
          <FileProtectOutlined />
          {t('legal.title')}
        </Space>
      }
      loading={loading}
    >
      {!loading && items.length > 0 && <Tabs items={items} />}
    </Card>
  )
}
