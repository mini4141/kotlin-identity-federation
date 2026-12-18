{{- define "idhub.image" -}}{{ .Values.image.registry }}/{{ .name }}:{{ .Values.image.tag }}{{- end -}}
{{- define "idhub.labels" -}}
app.kubernetes.io/part-of: idhub
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}
{{/* Secret env for every workload; with Key Vault the CSI volume below must be mounted for the Secret to sync */}}
{{- define "idhub.secretEnv" -}}
envFrom:
  - secretRef: { name: idhub-secrets }
{{- end -}}
{{- define "idhub.csiVolume" -}}
{{- if eq .Values.secrets.mode "keyvault" }}
- name: kv
  csi:
    driver: secrets-store.csi.k8s.io
    readOnly: true
    volumeAttributes: { secretProviderClass: idhub-kv }
{{- end }}
{{- end -}}
{{- define "idhub.csiMount" -}}
{{- if eq .Values.secrets.mode "keyvault" }}
- { name: kv, mountPath: /mnt/kv, readOnly: true }
{{- end }}
{{- end -}}
{{- define "idhub.openamAlias" -}}
hostAliases:
  - ip: {{ .Values.openamClusterIP }}
    hostnames: [openam.example.test]
{{- end -}}
