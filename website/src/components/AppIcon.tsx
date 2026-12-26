interface AppIconProps {
  size?: number
  className?: string
}

export function AppIcon({ size = 32, className }: AppIconProps) {
  const id = `ps-icon-${size}`

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 100 100"
      fill="none"
      className={className}
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={`${id}-bg`} x1="8" y1="8" x2="92" y2="92" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#29336B" />
          <stop offset="52%" stopColor="#171C3D" />
          <stop offset="100%" stopColor="#0F1229" />
        </linearGradient>
        <radialGradient id={`${id}-glow`} cx="78%" cy="22%" r="68%">
          <stop offset="0%" stopColor="#6185FA" stopOpacity="0.34" />
          <stop offset="100%" stopColor="#6185FA" stopOpacity="0" />
        </radialGradient>
        <linearGradient id={`${id}-top`} x1="40" y1="18" x2="82" y2="54" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#F0F5FF" stopOpacity="0.94" />
          <stop offset="100%" stopColor="#C4D9FF" stopOpacity="0.86" />
        </linearGradient>
        <linearGradient id={`${id}-bottom`} x1="40" y1="59" x2="82" y2="82" gradientUnits="userSpaceOnUse">
          <stop offset="0%" stopColor="#B8D1FF" stopOpacity="0.44" />
          <stop offset="100%" stopColor="#7594F5" stopOpacity="0.32" />
        </linearGradient>
        <clipPath id={`${id}-clip`}>
          <rect x="8" y="8" width="84" height="84" rx="19" />
        </clipPath>
      </defs>
      <g clipPath={`url(#${id}-clip)`}>
        <rect x="8" y="8" width="84" height="84" fill={`url(#${id}-bg)`} />
        <rect x="8" y="8" width="84" height="84" fill={`url(#${id}-glow)`} />
        <rect
          x="17.5"
          y="17.5"
          width="18.8"
          height="65"
          rx="5.5"
          fill="rgba(224,235,255,0.22)"
          stroke="rgba(255,255,255,0.36)"
          strokeWidth="0.9"
        />
        <rect x="20.5" y="29" width="12.8" height="6.2" rx="3" fill="rgba(107,173,255,0.95)" />
        <rect x="20.5" y="40" width="12.8" height="6.2" rx="3" fill="rgba(255,255,255,0.68)" />
        <rect x="20.5" y="51" width="9.7" height="6.2" rx="3" fill="rgba(255,255,255,0.45)" />
        <rect x="20.5" y="62" width="12.8" height="6.2" rx="3" fill="rgba(122,219,184,0.82)" />
        <rect
          x="40.5"
          y="17.5"
          width="42"
          height="34.5"
          rx="5.5"
          fill={`url(#${id}-top)`}
          stroke="rgba(255,255,255,0.42)"
          strokeWidth="0.9"
        />
        <path
          d="M40.5 23a5.5 5.5 0 0 1 5.5-5.5h31a5.5 5.5 0 0 1 5.5 5.5v3h-42v-3z"
          fill="rgba(255,255,255,0.30)"
        />
        <circle cx="45.6" cy="21.8" r="1.9" fill="#4D8AFA" />
        <rect
          x="40.5"
          y="56.2"
          width="42"
          height="26.3"
          rx="5.5"
          fill={`url(#${id}-bottom)`}
          stroke="rgba(255,255,255,0.42)"
          strokeWidth="0.9"
        />
        <path
          d="M40.5 61.7a5.5 5.5 0 0 1 5.5-5.5h31a5.5 5.5 0 0 1 5.5 5.5v1.6h-42v-1.6z"
          fill="rgba(255,255,255,0.22)"
        />
        <circle cx="45.6" cy="59.8" r="1.6" fill="#57CCA8" />
      </g>
      <rect x="8" y="8" width="84" height="84" rx="19" stroke="rgba(255,255,255,0.24)" strokeWidth="1" />
    </svg>
  )
}
