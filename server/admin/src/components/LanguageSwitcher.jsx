import React from 'react'
import { Dropdown, Button } from 'antd'
import { GlobalOutlined } from '@ant-design/icons'
import { useLang } from './LocaleProvider'

const ITEMS = [
  { key: 'zh', label: '中文' },
  { key: 'ja', label: '日本語' },
  { key: 'en', label: 'English' },
]

export default function LanguageSwitcher({ color }) {
  const { lang, setLang } = useLang()

  return (
    <Dropdown
      menu={{
        items: ITEMS,
        selectable: true,
        selectedKeys: [lang],
        onClick: ({ key }) => setLang(key),
      }}
      trigger={['click']}
      placement="bottomRight"
    >
      <Button
        type="text"
        icon={<GlobalOutlined style={{ fontSize: 18, color }} />}
        style={{ color }}
      />
    </Dropdown>
  )
}
