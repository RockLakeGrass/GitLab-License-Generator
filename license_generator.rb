#!/usr/bin/env ruby
# frozen_string_literal: true

require "openssl"
require "gitlab/license"

# ============================================
# 1. 生成 RSA 密钥对
# ============================================
key_pair = OpenSSL::PKey::RSA.generate(2048)
File.open("license_key", "w") { |f| f.write(key_pair.to_pem) }

public_key = key_pair.public_key
File.open("license_key.pub", "w") { |f| f.write(public_key.to_pem) }

# ============================================
# 2. 使用私钥“签署”许可证
# ============================================
private_key = OpenSSL::PKey::RSA.new File.read("license_key")
Gitlab::License.encryption_key = private_key

# ============================================
# 3. 构造许可证对象
# ============================================
license = Gitlab::License.new
license.licensee = {
  "Name" => "Your Name",
  "Company" => "Your Company",
  "Email" => "your_email@example.com",
}
license.starts_at = Date.new(2025, 1, 1)
license.expires_at = Date.new(2999, 1, 1)
license.notify_admins_at = Date.new(2998, 12, 1)
license.notify_users_at = Date.new(2998, 12, 1)
license.block_changes_at = Date.new(2999, 1, 1)

# ⭐ 关键修正：将 cloud_licensing 和 offline_cloud_licensing 设置为顶层属性
license.cloud_licensing_enabled = true
license.offline_cloud_licensing_enabled = true

# ============================================
# 4. 限制（restrictions）：计划、用户数、附加组件
# ============================================
license.restrictions = {
  plan: 'ultimate',
  add_on_products: {
    'self_hosted_dap' => [
      {
        quantity: 100000000,
        started_on: '2025-01-01',
        expires_on: '2999-01-01',
        purchase_xid: 'ORDER-000000',
        trial: false
      }
    ]
  }
}

# ============================================
# 5. 导出许可证文件
# ============================================
puts "License:"
puts license

data = license.export
puts "Exported license:"
puts data
File.open("GitLabBV.gitlab-license", "w") { |f| f.write(data) }

# ============================================
# 6. 验证导入（使用公钥）
# ============================================
public_key = OpenSSL::PKey::RSA.new File.read("license_key.pub")
Gitlab::License.encryption_key = public_key

data = File.read("GitLabBV.gitlab-license")
$license = Gitlab::License.import(data)

puts "Imported license:"
puts $license

unless $license
  raise "The license is invalid."
end

if $license.restricted?(:active_user_count)
  active_user_count = 10000
  if active_user_count > $license.restrictions[:active_user_count]
    raise "The active user count exceeds the allowed amount!"
  end
end

if $license.notify_admins?
  puts "The license is due to expire on #{$license.expires_at}."
end

if $license.notify_users?
  puts "The license is due to expire on #{$license.expires_at}."
end

module Gitlab
  class GitAccess
    def check(cmd, changes = nil)
      if $license.block_changes?
        return build_status_object(false, "License expired")
      end
    end
  end
end

puts "This instance of GitLab Enterprise Edition is licensed to:"
$license.licensee.each do |key, value|
  puts "#{key}: #{value}"
end

if $license.expired?
  puts "The license expired on #{$license.expires_at}"
elsif $license.will_expire?
  puts "The license will expire on #{$license.expires_at}"
else
  puts "The license will never expire."
end
