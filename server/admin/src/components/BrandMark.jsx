import React from 'react'
import { gradientBrand } from '../brand/tokens'

// Standard waveform mark (red gradient square + 7 symmetric white bars)
const HEIGHTS = [0.30, 0.52, 0.74, 0.95, 0.74, 0.52, 0.30]

export default function BrandMark({ size = 32, radius = 8 }) {
  return (
    <span style={{
      width: size, height: size, borderRadius: radius,
      background: gradientBrand,
      display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
      gap: size * 0.047,
      boxShadow: '0 2px 6px rgba(255,59,48,.3)', flex: 'none',
    }}>
      {HEIGHTS.map((h, i) => (
        <span key={i} style={{
          width: size * 0.074,
          height: size * 0.46 * h,
          background: '#fff',
          borderRadius: size * 0.04,
        }} />
      ))}
    </span>
  )
}
