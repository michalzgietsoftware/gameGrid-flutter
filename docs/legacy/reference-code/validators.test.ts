import { describe, it, expect } from "vitest";
import { validateChangePassword, ChangePasswordSchema } from "./validators";
import { VALIDATION_MESSAGES } from "./validationMessages";

describe("ChangePassword Validation", () => {
  describe("validateChangePassword", () => {
    it("should validate correct password change data", () => {
      const result = validateChangePassword({
        old_password: "oldpassword123",
        password: "newpassword123",
        confirm_password: "newpassword123",
      });

      expect(result.success).toBe(true);
      if (result.success) {
        expect(result.data.old_password).toBe("oldpassword123");
        expect(result.data.password).toBe("newpassword123");
        expect(result.data.confirm_password).toBe("newpassword123");
      }
    });

    it("should fail when old_password is missing", () => {
      const result = validateChangePassword({
        password: "newpassword123",
        confirm_password: "newpassword123",
      });

      expect(result.success).toBe(false);
      if (!result.success) {
        // Zod uses "Required" for missing required fields
        expect(result.errors.old_password).toBeDefined();
        expect(result.errors.old_password.length).toBeGreaterThan(0);
      }
    });

    it("should fail when old_password is empty", () => {
      const result = validateChangePassword({
        old_password: "",
        password: "newpassword123",
        confirm_password: "newpassword123",
      });

      expect(result.success).toBe(false);
      if (!result.success) {
        expect(result.errors.old_password).toContain(VALIDATION_MESSAGES.OLD_PASSWORD_REQUIRED);
      }
    });

    it("should fail when new password is too short", () => {
      const result = validateChangePassword({
        old_password: "oldpassword123",
        password: "short",
        confirm_password: "short",
      });

      expect(result.success).toBe(false);
      if (!result.success) {
        expect(result.errors.password).toContain(VALIDATION_MESSAGES.PASSWORD_MIN_LENGTH);
      }
    });

    it("should fail when passwords do not match", () => {
      const result = validateChangePassword({
        old_password: "oldpassword123",
        password: "newpassword123",
        confirm_password: "differentpassword",
      });

      expect(result.success).toBe(false);
      if (!result.success) {
        expect(result.errors.confirm_password).toContain(VALIDATION_MESSAGES.PASSWORDS_DO_NOT_MATCH);
      }
    });

    it("should fail when confirm_password is missing", () => {
      const result = validateChangePassword({
        old_password: "oldpassword123",
        password: "newpassword123",
      });

      expect(result.success).toBe(false);
      if (!result.success) {
        expect(result.errors.confirm_password).toBeDefined();
      }
    });

    it("should accept exactly 8 characters (minimum length)", () => {
      const result = validateChangePassword({
        old_password: "oldpass8",
        password: "newpass8",
        confirm_password: "newpass8",
      });

      expect(result.success).toBe(true);
    });

    it("should accept very long passwords", () => {
      const longPassword = "a".repeat(100);
      const result = validateChangePassword({
        old_password: longPassword,
        password: longPassword,
        confirm_password: longPassword,
      });

      expect(result.success).toBe(true);
    });

    it("should fail with multiple validation errors", () => {
      const result = validateChangePassword({
        old_password: "",
        password: "short",
        confirm_password: "different",
      });

      expect(result.success).toBe(false);
      if (!result.success) {
        // Should have errors for old_password, password, and confirm_password
        expect(result.errors.old_password).toBeDefined();
        expect(result.errors.password).toBeDefined();
        expect(result.errors.confirm_password).toBeDefined();
      }
    });
  });

  describe("ChangePasswordSchema", () => {
    it("should parse valid data correctly", () => {
      const data = {
        old_password: "oldpassword123",
        password: "newpassword123",
        confirm_password: "newpassword123",
      };

      const result = ChangePasswordSchema.safeParse(data);
      expect(result.success).toBe(true);
    });

    it("should reject invalid data", () => {
      const data = {
        old_password: "",
        password: "short",
        confirm_password: "different",
      };

      const result = ChangePasswordSchema.safeParse(data);
      expect(result.success).toBe(false);
    });
  });
});
